#!/bin/sh
# =========================================================================
# Installe BlastEm 1.0.0 instrumenté, pour tester des ROM 32X en headless.
#   - dépendances Ubuntu (SDL2, GLEW, zlib) ;
#   - sources du tag v1.0.0 depuis retrodev.com ;
#   - patch d'instrumentation (captures PPM, journal FS/VBlank, timing
#     H_INT/SFT et état SH2), plus correction du pipeline au reset SH2 ;
#   - compilation sans Nuklear, zstd ni lzma (sans OpenGL ne compile pas).
# Usage : setup_blastem.sh [répertoire]   (défaut : ~/emu)
# Résultat : <répertoire>/blastem-v1.0.0/blastem
# =========================================================================
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
DEST=${1:-$HOME/emu}
mkdir -p "$DEST"
cd "$DEST"

apt-get install -y libsdl2-dev libglew-dev libgl-dev zlib1g-dev pkg-config >/dev/null

if [ ! -d blastem-v1.0.0 ]; then
  curl -sS -m 300 -o blastem-v1.0.0.tar.gz \
    https://www.retrodev.com/repos/blastem/archive/v1.0.0.tar.gz
  tar xzf blastem-v1.0.0.tar.gz
fi
cd blastem-v1.0.0
if ! grep -q "BLASTEM_FS_LOG" 32x_video.c; then
  patch -p1 < "$HERE/blastem-1.0.0-instrumentation.patch"
fi
if ! grep -A12 '^sh2_reset$' sh2.cpu | grep -q "prefetch_full = 0"; then
  patch -p1 < "$HERE/blastem-1.0.0-reset.patch"
fi
if grep -q "SFT_WRITE" 32x.c && grep -q "HINT_ACK" 32x.c && \
   grep -q "COMM_WRITE" 32x.c && \
   grep -q "HINT_RAISE" 32x_video.c; then
  :
elif grep -q "SFT_WRITE" 32x.c || grep -q "HINT_ACK" 32x.c || \
     grep -q "COMM_WRITE" 32x.c || \
     grep -q "HINT_RAISE" 32x_video.c; then
  echo "Instrumentation H_INT/SFT/COMM partiellement appliquee" >&2
  exit 1
else
  patch -p1 < "$HERE/blastem-1.0.0-sft.patch"
fi
make -j"$(nproc)" NONUKLEAR=1 NOZSTD=1 NOLZMA=1 blastem >build.log 2>&1 \
  || { tail -20 build.log; exit 1; }
echo "$DEST/blastem-v1.0.0/blastem"
