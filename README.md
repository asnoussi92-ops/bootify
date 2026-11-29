# Auto Bootloader Cortex-M

Bootloader automobile ecrit *from scratch* en C11 embarque (acces registres directs,
sans HAL, sans allocation dynamique), cible **ARM Cortex-M4** emulee sous **QEMU**
(`netduinoplus2`, SoC STM32F405).

## Milestone 1 - v0.1.0-m1 : "Bare-Metal Boot & UART Hello World"

Objectif : obtenir un produit minimal, compilable et testable immediatement :

- table des vecteurs + `Reset_Handler` (copie `.data`, zero `.bss`, appel de `main()`) ;
- linker script strictement limite a la zone Bootloader (32 Ko de Flash) ;
- driver USART1 bare-metal (envoi de caracteres / chaines) ;
- banniere `[BOOTLOADER v0.1.0-m1] System Initialized...` puis boucle d'attente propre ;
- chaine de build `make` et archive de release versionnee.

La cartographie memoire globale (Bootloader 32 Ko, Shared Config 16 Ko, Slot A 224 Ko,
Slot B 224 Ko) et les regles de codage sont dans `.claude/ARCHITECTURE.md`.

## Prerequis

- `arm-none-eabi-gcc` (+ `objcopy`, `size`) - toolchain ARM bare-metal
- `make` (GNU make >= 3.82)
- `qemu-system-arm`
- `zip` ou `python3` (creation de l'archive de release)
- `git` (+ SourceGit pour l'interface graphique)

Exemple Debian/Ubuntu :

    sudo apt install gcc-arm-none-eabi binutils-arm-none-eabi make qemu-system-arm zip git

## Commandes

    make all        # compile build/bootloader.elf et build/bootloader.bin
    make run        # lance QEMU (-nographic) ; quitter avec Ctrl-A puis X
    make check      # lance QEMU 3 s et verifie la banniere (PASS/FAIL)
    make release    # cree releases/bootloader-v0.1.0-m1.zip
    make clean      # supprime build/
    make distclean  # supprime build/ et releases/

Sortie attendue de `make run` :

    [BOOTLOADER v0.1.0-m1] System Initialized...

## Release et deploiement

`make release` produit `releases/bootloader-v0.1.0-m1.zip` contenant les sources,
`bootloader.bin`, `VERSION.txt` et `deploy_from_archive.sh`.

Pour redeployer ailleurs, dans un dossier vierge :

    ./deploy_from_archive.sh bootloader-v0.1.0-m1.zip mon-dossier
    # NO_RUN=1 ./deploy_from_archive.sh ...   pour ne pas lancer QEMU

Le script dezippe, initialise un depot Git (branche `main`), compile, committe puis
lance la simulation QEMU.
