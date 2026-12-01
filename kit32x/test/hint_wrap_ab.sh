#!/bin/sh
# =========================================================================
# Test A/B du correctif H_INT de BlastEm (blastem-1.0.0-hint-wrap.patch).
#
# s32x_cycles_to_hint() de BlastEm 1.0.0 se trompe dans deux cas :
# - sur la dernière ligne (312), après le début du HBlank, l'échéance est
#   négative : le SH2 reprend H_INT en boucle jusqu'à la ligne 0 ;
# - exactement à HBLANK_START, elle est d'une ligne trop tôt (H_INT en
#   ligne 311, hors de toute H_INT autorisée).
# Le nombre d'H_INT pendant le VBlank varie donc d'une trame à l'autre.
# SuperVDP compte les H_INT : ses SFT se décalent certaines trames, et
# des lignes scintillent.
#
# Le script, sans rien modifier dans le projet ni dans le BlastEm existant :
#   1. copie BlastEm instrumenté (…-hintwrap), y applique le correctif et
#      le compile ;
#   2. construit, dans une copie du projet, une ROM dont la vue part de
#      scrollA = SCROLL_A (immobile) ;
#   3. lance la même ROM dans les deux BlastEm (A : actuel, B : corrigé) ;
#   4. compare la stabilité des trames (sft_frames.py).
#
# Usage : hint_wrap_ab.sh [SCROLL_A] [TRAMES]   (défaut : 238 240)
# Variables : BLASTEM_DIR (BlastEm instrumenté existant), FIX_DIR,
#             ICD, BIOS, WORK (défaut /tmp/supervdp-hintwrap), MAKE_ARGS
#             (options de make pour BlastEm)
# =========================================================================
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
PROJECT_ROOT=$(cd "$HERE/../.." && pwd)
BLASTEM_DIR=${BLASTEM_DIR:-$HOME/emu/instrumented/blastem-v1.0.0}
FIX_DIR=${FIX_DIR:-$BLASTEM_DIR-hintwrap}
ICD=${ICD:-$PROJECT_ROOT/bios/ICD_MARS.BIN}
BIOS=${BIOS:-$PROJECT_ROOT/bios}
WORK=${WORK:-/tmp/supervdp-hintwrap}
SCROLL_A=${1:-238}
FRAMES=${2:-240}
SCROLL_B=$(( (SCROLL_A * 11 + 7) / 14 ))   # comme scaleScroll() de demo.c

[ -x "$BLASTEM_DIR/blastem" ] || { echo "BlastEm introuvable : $BLASTEM_DIR/blastem" >&2; exit 1; }
[ -f "$ICD" ] || { echo "ICD introuvable : $ICD" >&2; exit 1; }
mkdir -p "$WORK"

echo "== 1. BlastEm corrigé : $FIX_DIR"
[ -d "$FIX_DIR" ] || cp -Rp "$BLASTEM_DIR" "$FIX_DIR"
# 32x_video.c d'origine + correctif courant ; remplacé seulement s'il a
# changé, pour ne recompiler BlastEm que si nécessaire
patch -s -o "$WORK/32x_video.c" "$BLASTEM_DIR/32x_video.c" \
  < "$HERE/blastem-1.0.0-hint-wrap.patch"
cmp -s "$WORK/32x_video.c" "$FIX_DIR/32x_video.c" \
  || cp "$WORK/32x_video.c" "$FIX_DIR/32x_video.c"
cd "$FIX_DIR"
make -j4 $MAKE_ARGS blastem > "$WORK/blastem-build.log" 2>&1 \
  || { tail -20 "$WORK/blastem-build.log"; exit 1; }

echo "== 2. ROM scrollA=$SCROLL_A scrollB=$SCROLL_B"
ROMDIR="$WORK/SuperVDP-scroll$SCROLL_A"
mkdir -p "$ROMDIR"
rsync -a --delete --exclude .git --exclude /build/ --exclude '*.32x' \
  --exclude '*.mp4' "$PROJECT_ROOT/" "$ROMDIR/"
perl -pi -e "s/int scrollA = 0;/int scrollA = $SCROLL_A;/" "$ROMDIR/src/m68k/demo.c"
grep -q "int scrollA = $SCROLL_A;" "$ROMDIR/src/m68k/demo.c" \
  || { echo "demo.c : 'int scrollA = 0;' introuvable" >&2; exit 1; }
make -C "$ROMDIR" TITLE=SuperVDP ICD="$ICD" > "$WORK/rom-build.log" 2>&1 \
  || { tail -20 "$WORK/rom-build.log"; exit 1; }
ROM="$ROMDIR/SuperVDP-scroll$SCROLL_A.32x"

for variant in A B; do
  if [ "$variant" = A ]; then bin="$BLASTEM_DIR/blastem"; else bin="$FIX_DIR/blastem"; fi
  echo "== 3. Exécution $variant : $bin"
  rm -rf "$WORK/$variant"
  BLASTEM="$bin" BIOS="$BIOS" "$HERE/run_rom.sh" "$ROM" "$FRAMES" "$WORK/$variant" 1 \
    > "$WORK/$variant.run.txt" 2>&1 || { tail -20 "$WORK/$variant.run.txt"; exit 1; }
done

echo "== 4. Comparaison (A : BlastEm actuel, B : corrigé)"
python3 -I "$HERE/sft_frames.py" \
  --compose "$PROJECT_ROOT/build/host/test_compose" --scroll "$SCROLL_A" "$SCROLL_B" \
  "$WORK/A" "$WORK/B" | tee "$WORK/resume.txt"
echo "Résultats : $WORK (resume.txt, A/, B/)"
