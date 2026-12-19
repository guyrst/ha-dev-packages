#!/usr/bin/env bash
# Recharge les sous-repertoires du dossier contenant ce script.
# Par defaut : simulation ; --execute : suppression et copie effectives.
set -Eeuo pipefail

MODE="DRY-RUN"
case "${1:-}" in
    "") ;;
    --execute) MODE="EXECUTE" ;;
    -h|--help)
        printf 'Usage : %s [--execute]\n' "$0"
        exit 0 ;;
    *) printf 'Argument inconnu : %s\n' "$1" >&2; exit 2 ;;
esac
if (( $# > 1 )); then echo 'Un seul argument est permis.' >&2; exit 2; fi

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
DEST_DIR="$SCRIPT_DIR"
CONF_FILE="$SCRIPT_DIR/conf.sh"
LOG_FILE="$DEST_DIR/$(basename -- "$DEST_DIR").log"

# Le journal est cree aussi en simulation ; les copies et suppressions non.
exec > >(tee -- "$LOG_FILE") 2>&1
log() { printf '[%(%Y-%m-%d %H:%M:%S)T] [%s] %s\n' -1 "$MODE" "$*"; }
fatal() { log "ERREUR : $*"; exit 1; }
trap 'log "ECHEC ligne $LINENO (code $?)"' ERR

log '=================================================='
log "Debut | destination : $DEST_DIR"
log "Configuration : $CONF_FILE | journal : $LOG_FILE"
[[ -f "$CONF_FILE" ]] || fatal 'conf.sh introuvable.'
# Ce fichier est un script Bash de confiance, execute par source.
source "$CONF_FILE"
[[ -n "${SOURCE_DIR:-}" ]] || fatal 'SOURCE_DIR manquant.'
declare -p directories 2>/dev/null | grep -q 'declare -a ' || fatal 'directories doit etre un tableau Bash indexes : directories=(...)'
(( ${#directories[@]} > 0 )) || fatal 'La liste directories est vide.'
[[ -d "$SOURCE_DIR" ]] || fatal "Repertoire source absent : $SOURCE_DIR"
SOURCE_DIR="$(cd -- "$SOURCE_DIR" && pwd -P)"
[[ "$DEST_DIR" != / ]] || fatal 'Destination racine interdite.'
[[ "$SOURCE_DIR" != "$DEST_DIR" && "$SOURCE_DIR" != "$DEST_DIR/"* ]] || fatal 'La source se situe dans la destination : suppression interdite.'
[[ "$DEST_DIR" != "$SOURCE_DIR/"* ]] || fatal 'La destination se situe dans la source : copie recursive interdite.'

log "Source : $SOURCE_DIR"
log "Nombre de repertoires demandes : ${#directories[@]}"

# Tout verifier avant la premiere suppression.
for d in "${directories[@]}"; do
    [[ -n "$d" && "$d" != . && "$d" != .. && "$d" != */* ]] || fatal "Nom invalide dans directories : '$d' (noms directs uniquement)."
    [[ -d "$SOURCE_DIR/$d" && ! -L "$SOURCE_DIR/$d" ]] || fatal "Repertoire source absent ou lien symbolique : $SOURCE_DIR/$d"
    log "Source valide : $SOURCE_DIR/$d"
done

shopt -s nullglob dotglob
existing=()
for item in "$DEST_DIR"/*; do
    # On supprime uniquement les vrais repertoires, pas les liens symboliques.
    [[ -d "$item" && ! -L "$item" ]] && existing+=("$item")
done
log "Repertoires a supprimer : ${#existing[@]}"
for item in "${existing[@]}"; do
    log "SUPPRESSION : $item"
    if [[ "$MODE" == EXECUTE ]]; then rm -rf -- "$item"; fi
done

log "Repertoires a importer : ${#directories[@]}"
for d in "${directories[@]}"; do
    src="$SOURCE_DIR/$d"
    dst="$DEST_DIR/$d"
    [[ ! -e "$dst" && ! -L "$dst" || ( -d "$dst" && ! -L "$dst" ) ]] || fatal "La cible existe et n'est pas un repertoire ordinaire : $dst"
    log "COPIE : $src -> $dst"
    if [[ "$MODE" == EXECUTE ]]; then
        cp -av -- "$src" "$dst"
    fi
done
log "TERMINE | mode : $MODE"