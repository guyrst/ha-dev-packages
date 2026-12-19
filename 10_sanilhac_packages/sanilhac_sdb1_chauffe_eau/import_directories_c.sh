#!/usr/bin/env bash
# Importe des sous-repertoires depuis SOURCE_DIR (defini dans conf.sh), puis
# remplace "prefix" par le nom du repertoire racine, dans les noms et contenus.
# Par defaut : simulation (dry-run) ; --execute : modifications effectives.
#
# conf.sh attendu (meme dossier que ce script) :
#   SOURCE_DIR="/config/modele"
#   directories=(dossier1 dossier2)
#
# Concu pour Home Assistant OS (Alpine/BusyBox + bash) : aucune dependance perl.

# --- Garde : bash >= 4.4 obligatoire (syntaxe POSIX volontaire ici) ---------
if [ -z "${BASH_VERSION:-}" ]; then
    echo 'Ce script requiert bash : lancez "bash ./script.sh".' >&2
    exit 2
fi
if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
    echo 'bash >= 4.4 requis.' >&2
    exit 2
fi

set -Eeuo pipefail
export LC_ALL=C   # traitement octet par octet : pas d'erreur sur UTF-8 invalide

# --- Arguments ---------------------------------------------------------------
MODE="DRY-RUN"
if (( $# > 1 )); then
    echo 'Un seul argument est permis.' >&2
    exit 2
fi
case "${1:-}" in
    "") ;;
    --execute) MODE="EXECUTE" ;;
    -h|--help)
        printf 'Usage : %s [--execute]\n' "$0"
        exit 0 ;;
    *) printf 'Argument inconnu : %s\n' "$1" >&2; exit 2 ;;
esac

# --- Chemins -----------------------------------------------------------------
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
DEST_DIR="$SCRIPT_DIR"
CONF_FILE="$SCRIPT_DIR/conf.sh"

if [[ "$DEST_DIR" == / ]]; then
    echo 'Destination racine interdite.' >&2
    exit 1
fi

ROOT_NAME="$(basename -- "$DEST_DIR")"
LOG_FILE="$DEST_DIR/$ROOT_NAME.log"
readonly MODE SCRIPT_DIR DEST_DIR CONF_FILE ROOT_NAME LOG_FILE

# --- Fonctions ---------------------------------------------------------------
log() {
    printf '[%(%Y-%m-%d %H:%M:%S)T] [%s] %s\n' -1 "$MODE" "$*"
}

fatal() {
    log "ERREUR : $*"
    exit 1
}

# Vrai si les 8 premiers Ko ne contiennent aucun octet NUL (fichier texte).
is_text() {
    local total clean
    total="$(head -c 8192 -- "$1" | wc -c)"
    clean="$(head -c 8192 -- "$1" | tr -d '\000' | wc -c)"
    [[ "$total" -eq "$clean" ]]
}

LOCK_DIR=""
TEE_PID=""

cleanup() {
    local rc=$?
    if [[ -n "$LOCK_DIR" ]]; then
        rmdir -- "$LOCK_DIR" 2>/dev/null || true
    fi
    if [[ -n "$TEE_PID" ]]; then
        exec >&- 2>&-                       # ferme le tube -> tee se termine
        wait "$TEE_PID" 2>/dev/null || true # attend l'ecriture complete du journal
    fi
    return "$rc"
}

trap cleanup EXIT
trap 'rc=$?; log "ECHEC ligne $LINENO (code $rc)"' ERR
trap 'log "INTERROMPU"; exit 130' INT TERM

# --- Journalisation (ecran + fichier, en ajout) ------------------------------
exec > >(tee -a -- "$LOG_FILE") 2>&1
TEE_PID=$!

log '=================================================='
log "Debut | destination : $DEST_DIR"
log "Configuration : $CONF_FILE | journal : $LOG_FILE"

[[ "$ROOT_NAME" != *prefix* ]] ||
    fatal "Le nom racine contient lui-meme 'prefix' : remplacement ambigu."
[[ "$ROOT_NAME" != *$'\n'* ]] ||
    fatal 'Le nom racine contient un saut de ligne.'

# --- Configuration -----------------------------------------------------------
[[ -f "$CONF_FILE" ]] || fatal 'conf.sh introuvable.'

unset SOURCE_DIR directories   # on ne herite rien de l'environnement
# shellcheck source=/dev/null
source "$CONF_FILE"

[[ -n "${SOURCE_DIR:-}" ]] || fatal 'SOURCE_DIR manquant.'

[[ "$(declare -p directories 2>/dev/null)" == "declare -a"* ]] ||
    fatal 'directories doit etre un tableau Bash indexe.'

(( ${#directories[@]} > 0 )) || fatal 'La liste directories est vide.'

[[ -d "$SOURCE_DIR" ]] || fatal "Repertoire source absent : $SOURCE_DIR"

SOURCE_DIR="$(cd -- "$SOURCE_DIR" && pwd -P)"

[[ "$SOURCE_DIR" != "$DEST_DIR" && "$SOURCE_DIR" != "$DEST_DIR/"* ]] ||
    fatal 'La source se situe dans la destination : operation interdite.'

[[ "$DEST_DIR" != "$SOURCE_DIR/"* ]] ||
    fatal 'La destination se situe dans la source : copie recursive interdite.'

log "Source : $SOURCE_DIR"
log "Nom de remplacement : prefix -> $ROOT_NAME"
log "Nombre de repertoires demandes : ${#directories[@]}"

# Version echappee pour la partie "remplacement" de sed (\ & |).
SED_REPL="$(printf '%s' "$ROOT_NAME" | sed -e 's/[\\&|]/\\&/g')"

# --- Verrou contre les executions simultanees --------------------------------
lock_path="${TMPDIR:-/tmp}/import-$(printf '%s' "$DEST_DIR" | cksum | cut -d' ' -f1).lock"
if mkdir -- "$lock_path" 2>/dev/null; then
    LOCK_DIR="$lock_path"
else
    fatal "Une autre execution est en cours (sinon supprimez : $lock_path)"
fi

n_del=0; n_copy=0; n_content=0; n_ren=0

# --------------------------------------------------
# PHASE 1 : VERIFICATION DES SOURCES ET CIBLES
# --------------------------------------------------
declare -A seen=()
src_list=()
dst_list=()

for d in "${directories[@]}"; do
    [[ -n "$d" && "$d" != . && "$d" != .. && "$d" != */* && "$d" != *$'\n'* ]] ||
        fatal "Nom invalide dans directories : '$d'"

    [[ -d "$SOURCE_DIR/$d" && ! -L "$SOURCE_DIR/$d" ]] ||
        fatal "Repertoire source absent ou lien symbolique : $SOURCE_DIR/$d"

    new="${d//prefix/$ROOT_NAME}"

    [[ -z "${seen["$new"]:-}" ]] ||
        fatal "Plusieurs repertoires donnent la meme cible : $new"
    seen["$new"]=1

    if [[ -e "$DEST_DIR/$new" || -L "$DEST_DIR/$new" ]]; then
        [[ -d "$DEST_DIR/$new" && ! -L "$DEST_DIR/$new" ]] ||
            fatal "La cible existe et n'est pas un repertoire ordinaire : $DEST_DIR/$new"
    fi

    src_list+=("$SOURCE_DIR/$d")
    dst_list+=("$DEST_DIR/$new")
    log "Source valide : $SOURCE_DIR/$d -> $DEST_DIR/$new"
done

# --------------------------------------------------
# PHASE 2 : SUPPRESSION DES CIBLES EXISTANTES (uniquement celles reimportees)
# --------------------------------------------------
for dst in "${dst_list[@]}"; do
    [[ -d "$dst" ]] || continue
    log "SUPPRESSION : $dst"
    if [[ "$MODE" == EXECUTE ]]; then
        rm -rf -- "$dst"
    fi
    n_del=$((n_del + 1))
done

# --------------------------------------------------
# PHASE 3 : IMPORTATION
# --------------------------------------------------
for i in "${!src_list[@]}"; do
    log "COPIE : ${src_list[i]} -> ${dst_list[i]}"
    if [[ "$MODE" == EXECUTE ]]; then
        cp -a -- "${src_list[i]}" "${dst_list[i]}"
    fi
    n_copy=$((n_copy + 1))
done

# --------------------------------------------------
# PHASE 4 : REMPLACEMENT DANS LES CONTENUS
# (en dry-run on parcourt la source ; les chemins affiches sont ceux de la cible)
# --------------------------------------------------
log 'Debut du remplacement dans les contenus des fichiers.'

for i in "${!src_list[@]}"; do
    dst="${dst_list[i]}"
    if [[ "$MODE" == EXECUTE ]]; then base="$dst"; else base="${src_list[i]}"; fi

    while IFS= read -r -d '' file; do
        grep -qF -e 'prefix' -- "$file" || continue
        shown="$dst${file#"$base"}"

        if ! is_text "$file"; then
            log "IGNORE (binaire) : $shown"
            continue
        fi

        log "CONTENU : $shown -> remplacement prefix par $ROOT_NAME"
        if [[ "$MODE" == EXECUTE ]]; then
            sed -i -e "s|prefix|${SED_REPL}|g" -- "$file"
        fi
        n_content=$((n_content + 1))
    done < <(find "$base" -type f -print0)
done

# --------------------------------------------------
# PHASE 5 : REMPLACEMENT DANS LES NOMS
# --------------------------------------------------
log 'Debut du remplacement dans les noms de fichiers et repertoires.'

for i in "${!src_list[@]}"; do
    dst="${dst_list[i]}"
    if [[ "$MODE" == EXECUTE ]]; then base="$dst"; else base="${src_list[i]}"; fi

    # Liste figee AVANT les renommages ; -depth : elements les plus profonds d'abord.
    mapfile -d '' -t items < <(find "$base" -mindepth 1 -depth -name '*prefix*' -print0)

    for item in "${items[@]}"; do
        parent="${item%/*}"
        old_name="${item##*/}"
        new_name="${old_name//prefix/$ROOT_NAME}"
        new_path="$parent/$new_name"

        [[ ! -e "$new_path" && ! -L "$new_path" ]] ||
            fatal "Collision de nom : $dst${new_path#"$base"}"

        log "NOM : $dst${item#"$base"} -> $dst${new_path#"$base"}"
        if [[ "$MODE" == EXECUTE ]]; then
            mv -- "$item" "$new_path"
        fi
        n_ren=$((n_ren + 1))
    done
done

log "Bilan : $n_del suppression(s), $n_copy copie(s), $n_content fichier(s) modifie(s), $n_ren renommage(s)."
if [[ "$MODE" != EXECUTE ]]; then
    log 'Simulation : rien n a ete modifie. Relancez avec --execute pour appliquer.'
fi
log "TERMINE | mode : $MODE"