#!/usr/bin/env bash
# Retención de backups de la DB mtcg (VIT-61): conserva los últimos 4 dumps
# semanales (domingos) y los últimos 3 mensuales (día 1 de mes), más el dump
# más reciente. El resto de mtcg[-_]*.dump se elimina junto con su .sha256.
#
# Uso: backup-rotate.sh [DIR_BACKUPS]     (default: /srv/vitriol/backups)
#
# Cron en la VM .101 (usuario vitriol), media hora después de cada backup
# (VM en UTC: 06:30 UTC = 03:30 ART):
#   30 6 * * 0  /srv/vitriol/scripts/backup-rotate.sh /srv/vitriol/backups
#   30 6 1 * *  /srv/vitriol/scripts/backup-rotate.sh /srv/vitriol/backups
set -euo pipefail

dir="${1:-/srv/vitriol/backups}"
keep_weekly=4
keep_monthly=3

[ -d "$dir" ] || { echo "ERROR: no existe el directorio de backups: $dir"; exit 1; }

dump_date() {
  basename "$1" | sed -E 's/^mtcg[-_]([0-9]{4})([0-9]{2})([0-9]{2}).*/\1-\2-\3/'
}

es_domingo() { [ "$(date -d "$1" +%u)" = "7" ]; }
es_mensual() { [ "${1##*-}" = "01" ]; }

mapfile -t dumps < <(ls -1t "$dir"/mtcg[-_]*.dump 2>/dev/null || true)
if [ "${#dumps[@]}" -eq 0 ]; then
  echo "Sin dumps en $dir: nada que rotar."
  exit 0
fi

weeklies=()
monthlies=()
for f in "${dumps[@]}"; do
  d=$(dump_date "$f")
  if es_domingo "$d" && [ "${#weeklies[@]}" -lt "$keep_weekly" ]; then
    weeklies+=("$f")
  fi
  if es_mensual "$d" && [ "${#monthlies[@]}" -lt "$keep_monthly" ]; then
    monthlies+=("$f")
  fi
done

# El dump más reciente se conserva siempre: cubre backups corridos a mano
# en un día que no es domingo ni día 1.
declare -A conservar=()
for f in "${weeklies[@]}" "${monthlies[@]}" "${dumps[0]}"; do
  conservar["$f"]=1
done

removidos=0
for f in "${dumps[@]}"; do
  [ -n "${conservar[$f]:-}" ] && continue
  rm -f "$f" "$f.sha256"
  echo "removido: $(basename "$f")"
  removidos=$((removidos + 1))
done

echo "Retención OK: ${#conservar[@]} dump(s) conservados, $removidos removidos."
