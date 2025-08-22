#!/usr/bin/env bash
# filter_ids.sh — elimina filas cuyo primer campo (CorsikaId) sea 0005 o 0006
# Uso:
#   ./filter_ids.sh INPUT [OUTPUT]
# Si no das OUTPUT, escribe a STDOUT.

set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
  echo "Uso: $0 INPUT [OUTPUT]" >&2
  exit 1
fi

in="$1"
if [[ $# -eq 2 ]]; then
  out="$2"
  # Filtra preservando el espaciado original de las líneas
  # Quita solo las que comienzan (tras espacios opcionales) con 0005 o 0006 seguidas de espacio
  grep -Ev '^[[:space:]]*(0005|0006)[[:space:]]' "$in" > "$out"
else
  grep -Ev '^[[:space:]]*(0005|0006)[[:space:]]' "$in"
fi
