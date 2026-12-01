#!/bin/sh
# =========================================================================
# Lance une ROM 32X dans BlastEm instrumenté, en headless.
# Usage : run_rom.sh ROM TRAMES [SORTIE] [CAPTURE_TOUTES_LES_N]
#   ROM        : la ROM .32x
#   TRAMES     : trames réelles à émuler (60 = 1 s)
#   SORTIE     : répertoire des résultats (défaut : out_<nom de la ROM>)
#   N          : une capture PPM toutes les N trames réelles (défaut : 60,
#                0 = aucune)
# Il faut les BIOS 32X dans le répertoire BIOS (défaut : racine du projet) :
#   32X_G_BIOS.BIN, 32X_M_BIOS.BIN, 32X_S_BIOS.BIN
# Résultats dans SORTIE : frame_XXXXX.ppm, fs.log (VBlanks, échanges FS),
# comm.log (écritures COMM), sft.log (H_INT et écritures SFT horodatées),
# sh2_state.txt (état final),
# puis les résumés.
#
# Attention : en headless, BlastEm compte chaque trame Mega Drive DEUX
# fois. Ce script double donc -b et la période de capture ; les numéros
# des fichiers frame_XXXXX sont ceux de BlastEm (doublés).
# =========================================================================
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
PROJECT_ROOT=$(cd "$HERE/../.." && pwd)
BLASTEM=${BLASTEM:-$HOME/emu/instrumented/blastem-v1.0.0/blastem}
BIOS=${BIOS:-$PROJECT_ROOT}

if [ "$#" -lt 2 ]; then
  echo "Usage : $0 ROM TRAMES [SORTIE] [CAPTURE_TOUTES_LES_N]" >&2
  exit 2
fi

if [ ! -f "$1" ]; then
  echo "ROM introuvable : $1" >&2
  exit 1
fi
if [ ! -x "$BLASTEM" ]; then
  echo "BlastEm instrumenté introuvable ou non exécutable : $BLASTEM" >&2
  exit 1
fi
if [ ! -d "$BIOS" ]; then
  echo "Répertoire BIOS introuvable : $BIOS" >&2
  exit 1
fi
for bios_file in 32X_G_BIOS.BIN 32X_M_BIOS.BIN 32X_S_BIOS.BIN; do
  if [ ! -f "$BIOS/$bios_file" ]; then
    echo "BIOS manquant : $BIOS/$bios_file" >&2
    exit 1
  fi
done

ROM=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
FRAMES=$2
OUT=${3:-out_$(basename "$1" .32x)}
EVERY=${4:-60}
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)

cd "$BIOS"    # BlastEm cherche les BIOS dans le répertoire courant
SDL_AUDIODRIVER=dummy BLASTEM_FS_LOG=1 BLASTEM_SFT_LOG=1 BLASTEM_COMM_LOG=1 BLASTEM_SH2_STATE=1 \
  BLASTEM_DUMP_DIR="$OUT" BLASTEM_DUMP_EVERY=$((EVERY * 2)) \
  timeout 600 "$BLASTEM" -b $((FRAMES * 2)) -m 32x "$ROM" \
  > "$OUT/stdout.txt" 2> "$OUT/stderr.txt" || true
grep -E "^(FS|VBLK)" "$OUT/stderr.txt" > "$OUT/fs.log" || true
grep "^COMM_WRITE" "$OUT/stderr.txt" > "$OUT/comm.log" || true
grep -E "^(HINT_RAISE|HINT_CATCHUP|HINT_ACK|SFT_WRITE)" \
  "$OUT/stderr.txt" > "$OUT/sft.log" || true
grep -A6 "^M68K PC" "$OUT/stderr.txt" > "$OUT/sh2_state.txt" || true
python3 -I "$HERE/fs_stats.py" "$OUT/fs.log"
python3 -I "$HERE/sft_stats.py" "$OUT/sft.log"
cat "$OUT/sh2_state.txt"
