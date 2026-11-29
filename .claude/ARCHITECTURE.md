# ARCHITECTURE - Automotive Bootloader (Cortex-M, QEMU)

Document de reference pour toutes les sessions de developpement.
Version courante : **v0.2.0-m2** (Milestone 2 - Integrity & Boot Selection)

## 1. Cible et outillage

| Element            | Valeur                                                        |
|--------------------|---------------------------------------------------------------|
| Machine QEMU       | `netduinoplus2` (SoC STM32F405, coeur Cortex-M4)              |
| Pourquoi           | Flash 1 Mo : permet la cartographie 496 Ko (la `lm3s6965evb` n'a que 256 Ko) |
| Toolchain          | `arm-none-eabi-gcc`, `arm-none-eabi-objcopy`, `make`          |
| Emulateur          | `qemu-system-arm -M netduinoplus2 -nographic -kernel <elf>`   |
| Langage            | C11, freestanding, accès registres directs (aucune HAL)       |
| Flags coeur        | `-mcpu=cortex-m4 -mthumb -mfloat-abi=soft`                    |
| Chargement QEMU    | On charge l'**ELF** (le `.bin` est un livrable de release)    |
| Sortie QEMU        | Ctrl-A puis X                                                 |

## 2. Cartographie memoire globale (Flash)

Base Flash : `0x08000000` (aliasee en `0x00000000` au reset par QEMU/STM32).

| Region        | Debut        | Fin (incluse) | Taille  | Contenu                              |
|---------------|--------------|---------------|---------|--------------------------------------|
| Bootloader    | `0x08000000` | `0x08007FFF`  | 32 Ko   | Ce projet (vecteurs, code, rodata, image .data) |
| Shared Config | `0x08008000` | `0x0800BFFF`  | 16 Ko   | Parametres partages BL <-> application, flags de boot |
| Slot A        | `0x0800C000` | `0x08043FFF`  | 224 Ko  | Image applicative A                  |
| Slot B        | `0x08044000` | `0x0807BFFF`  | 224 Ko  | Image applicative B                  |
| (non utilise) | `0x0807C000` | `0x080FFFFF`  | 528 Ko  | Reserve                              |

Total alloue : 32 + 16 + 224 + 224 = 496 Ko (`0x0807C000` - `0x08000000` = `0x7C000`).

Constantes de reference (a reutiliser dans `bl_memory_map.h`, futures sessions) :

    BL_FLASH_BASE        0x08000000  size 0x00008000
    SHARED_CFG_BASE      0x08008000  size 0x00004000
    SLOT_A_BASE          0x0800C000  size 0x00038000
    SLOT_B_BASE          0x08044000  size 0x00038000

Note materiel reel (hors QEMU, qui n'emule pas l'effacement par secteur) :
sur un vrai STM32F405 les secteurs sont 4x16 Ko, 1x64 Ko, puis 128 Ko. La
Shared Config (16 Ko) est alignee sur le secteur 2. En revanche la limite du
Slot B (`0x08044000`) tombe a l'interieur du secteur 6 : ce point devra etre
retravaille avant tout portage sur cible reelle.

## 3. Cartographie memoire (SRAM)

Base SRAM : `0x20000000`, taille 128 Ko.

| Region         | Debut        | Taille | Contenu                                   |
|----------------|--------------|--------|-------------------------------------------|
| Bootloader RAM | `0x20000000` | 32 Ko  | `.data`, `.bss`, pile (`_estack` = `0x20008000`) |
| Application    | `0x20008000` | 96 Ko  | RAM reservee a l'application              |

La pile est pleine descendante, son sommet `_estack` est la fin de la RAM
bootloader. Le linker script verifie (`ASSERT`) que `.data` + `.bss` + 4 Ko de
pile minimale tiennent dans la RAM bootloader.

## 4. Peripheriques utilises (M1)

USART1 (console QEMU `-nographic`) :

| Registre        | Adresse      | Bits utilises                                   |
|-----------------|--------------|-------------------------------------------------|
| `USART1_SR`     | `0x40011000` | TXE = bit 7                                     |
| `USART1_DR`     | `0x40011004` | donnees (8 bits)                                |
| `USART1_BRR`    | `0x40011008` | diviseur (fck / baud, sur-echantillonnage x16)  |
| `USART1_CR1`    | `0x4001100C` | RE = bit 2, TE = bit 3, UE = bit 13             |
| `RCC_APB2ENR`   | `0x40023844` | USART1EN = bit 4                                |

Horloge supposee : HSI 16 MHz, 115200 bauds (BRR = 139 = 0x8B).
Sur carte reelle il faudrait en plus configurer GPIOA PA9/PA10 en AF7 ; ce
n'est pas necessaire sous QEMU.

## 5. Structure du depot

    .claude/ARCHITECTURE.md        ce document
    .gitignore
    Makefile                       all / run / check / clean / distclean / release
    README.md
    deploy_from_archive.sh         deploiement depuis l'archive de release
    bootloader/
      inc/                         en-tetes (uart.h, ...)
      src/                         sources (startup.c, uart.c, main.c, ...)
      linker/bootloader.ld         linker script (Flash 32 Ko, RAM 32 Ko)
    build/                         (ignore) sorties de compilation
    releases/                      (ignore) archives de release

## 6. Conventions de nommage

- Fichiers : `snake_case` minuscules (`uart.c`, `flash_if.h`).
- Fonctions publiques : `Module_Action` en PascalCase (`Uart_Init`, `Uart_PutString`).
- Fonctions/variables `static` : `snake_case` (`prv_wait_txe`) ; prefixe `prv_` pour les fonctions privees.
- Variables globales : prefixe `g_` (`g_isr_vector`) - a minimiser, jamais sans justification.
- Macros et constantes : `UPPER_SNAKE_CASE`, prefixees par le module (`UART_BAUDRATE`).
- Registres : macros `MODULE_REG` deferencant un `volatile uint32_t *`.
- Types : `<stdint.h>` / `<stddef.h>` uniquement (`uint8_t`, `uint32_t`, `size_t`).
  `int`/`char` nus interdits sauf `char` pour les chaines et `int main(void)`.
- Garde d'inclusion : `MODULE_H`.
- Symboles du linker : prefixe `_` (`_sdata`, `_estack`).

## 7. Regles de codage (style MISRA-like)

1. Zero allocation dynamique : `malloc`, `calloc`, `realloc`, `free` interdits.
2. Zero dependance externe : pas de HAL constructeur, pas de libc (`-nostdlib`, `-ffreestanding`).
3. Tout acces peripherique via pointeur `volatile` ; constantes avec suffixe `U`/`UL`.
4. Pas de recursion, pas de VLA, pas de `goto`, pas de `setjmp/longjmp`.
5. Un seul `return` par fonction quand c'est raisonnable ; toute valeur de retour d'erreur est verifiee.
6. Boucles d'attente materielle : toujours bornees par un timeout (a partir de M2 ; M1 utilise des attentes non bornees documentees).
7. Pas de conversion implicite entre types de largeurs/signes differents : casts explicites.
8. Compilation sans warning : `-Wall -Wextra -Werror` (surchargeable via `make WERROR=`).
9. Pas de fonction non declaree ; chaque module expose un `.h` minimal.
10. Pas de code mort, pas de `// TODO` committe sur `main`.
11. Les chaines et tables constantes sont `const` (placees en Flash, `.rodata`).
12. Les commentaires de code sont en anglais ; la documentation projet en francais.

## 8. Workflow Git / Releases

- Branches : `main` (stable), `feat/mN-<sujet>` par milestone.
- Commits : Conventional Commits (`feat(m1): ...`, `fix(uart): ...`, `docs: ...`).
- Chaque milestone produit un livrable compilable (`make all`), testable
  (`make run` / `make check`) et une archive `releases/bootloader-v<VERSION>.zip`.
- Tags : `v<VERSION>` (ex. `v0.1.0-m1`) poses apres validation.

## 9. Etat des milestones

| Milestone | Version    | Statut | Contenu                                      |
|-----------|------------|--------|----------------------------------------------|
| M1        | v0.1.0-m1  | livre  | Demarrage bare-metal, vecteurs, UART, bannieres |
| M2        | v0.2.0-m2  | livre  | memory map, CRC-32, SysTick, Shared Config, validation Slots A/B, selection |

## 10. Formats de donnees (M2)

Tous les champs sont des `uint32_t` little-endian ; aucune zone de padding.

Shared Config (32 octets a `0x08008000`) :

| Offset | Champ            | Valeur / role                                   |
|--------|------------------|-------------------------------------------------|
| 0x00   | `magic`          | `0x53434647` ('SCFG')                           |
| 0x04   | `layout_version` | 1                                               |
| 0x08   | `active_slot`    | 0 = Slot A, 1 = Slot B                          |
| 0x0C   | `boot_count`     | compteur de demarrages                          |
| 0x10   | `flags`          | reserve                                         |
| 0x14   | `reserved[2]`    | 0                                               |
| 0x1C   | `crc32`          | CRC-32 des 28 octets precedents                 |

En-tete d'image (32 octets au debut de chaque slot, payload juste apres) :

| Offset | Champ            | Valeur / role                                   |
|--------|------------------|-------------------------------------------------|
| 0x00   | `magic`          | `0x31474D49` ('IMG1')                           |
| 0x04   | `header_version` | 1                                               |
| 0x08   | `payload_size`   | octets, > 0 et <= taille du slot - 32           |
| 0x0C   | `payload_crc32`  | CRC-32 du payload                               |
| 0x10   | `entry_point`    | adresse absolue dans le payload, bit0 = 1 (Thumb) |
| 0x14   | `sw_version`     | version applicative                             |
| 0x18   | `reserved`       | 0                                               |
| 0x1C   | `header_crc32`   | CRC-32 des 28 octets precedents                 |

CRC-32 : IEEE 802.3 (poly `0xEDB88320`, init/xorout `0xFFFFFFFF`), valeur de
controle `"123456789"` = `0xCBF43926`. Python : `zlib.crc32`.

## 11. Politique de selection du slot (M2)

1. Slot prefere = `active_slot` de la Shared Config (A si config invalide).
2. Si le slot prefere est valide, il est selectionne.
3. Sinon, repli sur l'autre slot s'il est valide.
4. Sinon, le bootloader reste actif (aucun saut).

Le saut effectif (VTOR, MSP, branchement) est prevu en M3. L'attente TX de
l'UART reste non bornee jusqu'en M3 (regle n°6 appliquee a SysTick uniquement).
