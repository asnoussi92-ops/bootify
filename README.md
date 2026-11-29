# Auto Bootloader Cortex-M

Bootloader automobile ecrit *from scratch* en C11 embarque (acces registres directs,
sans HAL, sans allocation dynamique), cible **ARM Cortex-M4** emulee sous **QEMU**
(`netduinoplus2`, SoC STM32F405).

## Milestones

- **M1 - v0.1.0-m1** : demarrage bare-metal, vecteurs, driver USART1, banniere.
- **M2 - v0.2.0-m2** : memory map, CRC-32, base de temps SysTick 1 ms, bloc Shared Config
  (a `0x08008000`), en-tete d'image applicative, validation des Slots A/B et selection
  du slot (slot actif puis repli). Le saut vers l'application est prevu en M3.

La cartographie memoire et les regles de codage sont dans `.claude/ARCHITECTURE.md`.

## Prerequis

- `arm-none-eabi-gcc` (+ `objcopy`, `size`), `make` (>= 3.82), `qemu-system-arm`
- `python3` (generation de l'image de test, et archive si `zip` est absent), `zip`, `git`

Exemple Debian/Ubuntu :

    sudo apt install gcc-arm-none-eabi binutils-arm-none-eabi make qemu-system-arm zip python3 git

## Commandes

    make all          # build/bootloader.elf + build/bootloader.bin
    make run          # QEMU sans application (Slots vides) ; Ctrl-A puis X pour quitter
    make run-slota    # QEMU avec une image de test chargee en Slot A
    make check        # test automatique : Slots vides
    make check-slota  # test automatique : Slot A valide selectionne
    make release      # releases/bootloader-v0.2.0-m2.zip
    make clean        # supprime build/
    make distclean    # supprime build/ et releases/

Sortie attendue de `make run-slota` (extrait) :

    [BOOTLOADER v0.2.0-m2] System Initialized...
    [SELFTEST] CRC32 self-test: PASS
    [SELFTEST] SysTick self-test: PASS
    [CFG] Shared config INVALID - using defaults (active slot A)
    [SLOT A] VALID size=12 crc=0x... entry=0x0800C029 sw_ver=1
    [SLOT B] EMPTY (no image)
    [BOOT] Selected: Slot A

## Release et deploiement

    ./deploy_from_archive.sh bootloader-v0.2.0-m2.zip mon-dossier
    # NO_RUN=1 ./deploy_from_archive.sh ...   pour ne pas lancer QEMU
