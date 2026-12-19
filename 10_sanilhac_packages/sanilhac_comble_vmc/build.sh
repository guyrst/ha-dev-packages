#!/bin/bash

# Arrêt du script en cas d'erreur
set -euo pipefail

# Mode dry-run par défaut à false
DRY_RUN=true

# Vérification des arguments pour basculer en mode réel
for arg in "$@"; do
    case $arg in
        -l|--live|--execute)
            DRY_RUN=false
            shift
            ;;
    esac
done

# 1. Détermination stricte du répertoire de lancement et de la chaîne de substitution
CURRENT_DIR="$(cd "$(dirname "$0")" && pwd)"
SUBSTITUTION_STR=$(basename "$CURRENT_DIR")
PREFIX="prefix"
SCRIPT_NAME=$(basename "$0")

# Nom du fichier de log basé sur le nom du répertoire courant
LOG_FILE="${CURRENT_DIR}/${SUBSTITUTION_STR}.log"

# Initialisation du fichier de log
echo "=== Début du traitement - $(date) ===" > "$LOG_FILE"
echo "Répertoire de travail : $CURRENT_DIR" | tee -a "$LOG_FILE"
echo "Remplacement de '$PREFIX' par '$SUBSTITUTION_STR'" | tee -a "$LOG_FILE"

if [ "$DRY_RUN" = true ]; then
    echo "[MODE SIMULATION - DRY-RUN ACTIVÉ : Aucune modification ne sera appliquée]" | tee -a "$LOG_FILE"
fi

echo "--------------------------------------------------" | tee -a "$LOG_FILE"

# 2. Traitement du contenu des fichiers (uniquement dans ce répertoire et ses sous-dossiers)
echo "[INFO] Début de l'analyse du contenu des fichiers..." | tee -a "$LOG_FILE"

find "$CURRENT_DIR" -type f ! -name "$SCRIPT_NAME" ! -name "$SUBSTITUTION_STR.log" | while IFS= read -r file; do
    if grep -q "$PREFIX" "$file" 2>/dev/null; then
        if [ "$DRY_RUN" = true ]; then
            echo "[SIMULATION CONTENU] Remplacement dans : $file" | tee -a "$LOG_FILE"
        else
            echo "[CONTENU] Modification : $file" | tee -a "$LOG_FILE"
            sed "s/$PREFIX/$SUBSTITUTION_STR/g" "$file" > "${file}.tmp" && mv "${file}.tmp" "$file"
        fi
    else
        echo "[DEBUG] Aucun motif dans : $file" >> "$LOG_FILE"
    fi
done

# 3. Renommage des fichiers et dossiers (du plus profond au plus haut)
echo "[INFO] Début du renommage des fichiers et dossiers..." | tee -a "$LOG_FILE"

find "$CURRENT_DIR" -depth ! -path "$CURRENT_DIR" ! -name "$SCRIPT_NAME" ! -name "$SUBSTITUTION_STR.log" | while IFS= read -r target; do
    dir_name=$(dirname "$target")
    base_name=$(basename "$target")
    
    if [[ "$base_name" == *"$PREFIX"* ]]; then
        new_base_name="${base_name//$PREFIX/$SUBSTITUTION_STR}"
        new_target="$dir_name/$new_base_name"
        
        if [ "$DRY_RUN" = true ]; then
            echo "[SIMULATION RENOMMAGE] $target -> $new_target" | tee -a "$LOG_FILE"
        else
            echo "[RENOMMAGE] $target -> $new_target" | tee -a "$LOG_FILE"
            mv "$target" "$new_target"
        fi
    fi
done

echo "--------------------------------------------------" | tee -a "$LOG_FILE"
echo "=== Fin du traitement - $(date) ===" | tee -a "$LOG_FILE"