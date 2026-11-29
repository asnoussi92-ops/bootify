#!/usr/bin/env bash
# =============================================================================
# deploy_from_archive.sh - Deploie bootloader-v0.2.0-m2.zip dans un dossier vierge,
# initialise un depot Git (pret pour SourceGit), compile et lance QEMU.
#
# Usage : ./deploy_from_archive.sh [archive.zip] [dossier_cible]
#         NO_RUN=1 ./deploy_from_archive.sh ...   (ne lance pas QEMU)
# =============================================================================
set -euo pipefail

VERSION="0.2.0-m2"
ARCHIVE_IN="${1:-bootloader-v${VERSION}.zip}"
TARGET_DIR="${2:-bootloader-m1-deployed}"

log() { printf '[deploy] %s\n' "$*"; }
die() { printf '[deploy] ERREUR: %s\n' "$*" >&2; exit 1; }

git_commit() {
    if git config user.name >/dev/null 2>&1 && git config user.email >/dev/null 2>&1; then
        git commit "$@"
    else
        git -c user.name="Deploy Script" -c user.email="deploy@example.invalid" commit "$@"
    fi
}

[ -f "$ARCHIVE_IN" ] || die "archive introuvable : $ARCHIVE_IN"
ARCHIVE_ABS="$(cd "$(dirname "$ARCHIVE_IN")" && pwd)/$(basename "$ARCHIVE_IN")"

for cmd in git make arm-none-eabi-gcc arm-none-eabi-objcopy arm-none-eabi-size; do
    command -v "$cmd" >/dev/null 2>&1 || die "outil manquant : $cmd"
done

if [ -d "$TARGET_DIR" ] && [ -n "$(ls -A "$TARGET_DIR")" ]; then
    die "le dossier cible '$TARGET_DIR' n'est pas vide"
fi
mkdir -p "$TARGET_DIR"

log "Extraction de $ARCHIVE_IN vers $TARGET_DIR ..."
if command -v unzip >/dev/null 2>&1; then
    unzip -q "$ARCHIVE_ABS" -d "$TARGET_DIR"
elif command -v python3 >/dev/null 2>&1; then
    python3 -m zipfile -e "$ARCHIVE_ABS" "$TARGET_DIR"
else
    die "il faut 'unzip' ou 'python3' pour extraire l'archive"
fi

cd "$TARGET_DIR"
chmod +x deploy_from_archive.sh 2>/dev/null || true

log "Initialisation du depot Git (branche main)..."
git init -q
git symbolic-ref HEAD refs/heads/main

log "Compilation..."
make all

git add .
git_commit -q -m "chore: import bootloader v${VERSION} from release archive"
log "Depot pret : ouvre '$(pwd)' dans SourceGit."

if [ "${NO_RUN:-0}" = "1" ]; then
    log "NO_RUN=1 : simulation non lancee. Utilise 'make run'."
    exit 0
fi

command -v qemu-system-arm >/dev/null 2>&1 || die "qemu-system-arm absent (installe-le puis lance 'make run')"
log "Lancement de QEMU (Ctrl-A puis X pour quitter)..."
make run
