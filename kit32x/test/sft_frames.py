"""Stabilité des trames d'une ou plusieurs exécutions de run_rom.sh.

Pour chaque répertoire (sortie de run_rom.sh, avec stderr.txt et les
captures frame_XXXXX.ppm prises à chaque trame) :
  - motif SFT de chaque trame : valeurs écrites par le Master pendant
    l'affichage (v < 224), et nombre d'H_INT acquittées pendant le
    VBlank ; une scène immobile doit donner un seul motif ;
  - captures PPM consécutives qui diffèrent ;
  - avec --compose et --scroll : chaque ligne de chaque capture comparée
    au rendu de référence de test_compose, pour trouver les lignes
    affichées avec un mauvais décalage.

Usage : sft_frames.py [--skip N] [--compose test_compose --scroll XA XB]
                      REPERTOIRE...
"""
import argparse
import collections
import os
import re
import subprocess
import sys
import tempfile

SCREEN_W, SCREEN_H = 320, 224


def load_frames(path):
    frames, current = [], None
    with open(os.path.join(path, "stderr.txt"), errors="replace") as f:
        for line in f:
            if line.startswith("VBLK debut"):
                current = {"writes": [], "vblank_acks": 0}
                frames.append(current)
            elif current is None:
                continue
            elif line.startswith(("SFT_WRITE ", "HINT_ACK ")):
                v = int(re.search(r"\bv=(\d+)", line).group(1))
                if line.startswith("HINT_ACK "):
                    if v >= SCREEN_H:
                        current["vblank_acks"] += 1
                elif v < SCREEN_H:
                    new = int(re.search(r"\bnew=([0-9A-Fa-f]+)", line).group(1), 16)
                    current["writes"].append((v, new & 1))
    return frames


def load_ppm(path):
    """Capture PPM, chaque composante ramenée à 5 bits (la palette 32X) :
    BlastEm et test_compose ne convertissent pas les couleurs en RGB 8 bits
    tout à fait de la même façon."""
    data = open(path, "rb").read()
    end = data.find(b"\n255\n")
    width, height = map(int, data[:end].split()[1:3])
    return width, height, data[end + 5:].translate(QUANTIZE)


QUANTIZE = bytes(v >> 3 for v in range(256))


def transitions(pattern):
    return [v for (v, x), (_, prev) in zip(pattern[1:], pattern) if x != prev]


def find_crop(actual, reference):
    """Position de l'écran 320 × 224 dans la capture (bordures comprises) :
    celle où le plus de lignes coïncident avec la référence."""
    aw, ah, a = actual
    _, _, r = reference
    row = SCREEN_W * 3
    best = None
    for y0 in range(ah - SCREEN_H // 2):
        for x0 in range(aw - SCREEN_W + 1):
            score = sum(a[((y + y0) * aw + x0) * 3:][:row] == r[y * row:(y + 1) * row]
                        for y in range(min(SCREEN_H, ah - y0)))
            if best is None or score > best[0]:
                best = (score, x0, y0)
    return best[1], best[2]


def row_errors(actual, reference, x0, y0):
    """Lignes fausses : {y: décalage horizontal qui la fait coïncider}."""
    aw, ah, a = actual
    _, _, r = reference
    row = SCREEN_W * 3
    bad = {}
    for y in range(min(SCREEN_H, ah - y0)):  # la capture peut couper le bas
        ref = r[y * row:(y + 1) * row]
        ai = ((y + y0) * aw + x0) * 3
        if a[ai:ai + row] == ref:
            continue
        found = "?"
        for dx in (-1, 1):
            lo = ai + (1 + dx) * 3
            if a[lo:lo + row - 6] == ref[3:row - 3]:
                found = f"{dx:+d}"
        bad[y] = found
    return bad


def report(path, args, reference):
    print(f"\n### {path}")
    frames = load_frames(path)[args.skip:-1]
    if not frames:
        print("pas assez de trames")
        return
    patterns = collections.Counter(tuple(f["writes"]) for f in frames)
    majority, count = patterns.most_common(1)[0]
    print(f"Trames analysées : {len(frames)} ; motifs SFT distincts : {len(patterns)}"
          f" ; trames hors motif majoritaire : {len(frames) - count}")
    print(f"Écritures SFT par trame (motif majoritaire) : {len(majority)} ;"
          f" changements de valeur aux écritures v = {transitions(majority)}")
    deviants = [i for i, f in enumerate(frames) if tuple(f["writes"]) != majority]
    for i in deviants[:8]:
        print(f"  trame {i + args.skip} : {len(frames[i]['writes'])} écritures,"
              f" changements à v = {transitions(frames[i]['writes'])}")
    acks = collections.Counter(f["vblank_acks"] for f in frames)
    print("H_INT acquittées pendant le VBlank, par trame : "
          + ", ".join(f"{n} → {c} trames" for n, c in sorted(acks.items())))

    ppms = sorted(p for p in os.listdir(path) if re.match(r"frame_\d+\.ppm$", p))
    ppms = [p for p in ppms if int(p[6:11]) >= 2 * (args.skip + 2)]
    images = [load_ppm(os.path.join(path, p)) for p in ppms]
    changed = collections.Counter()
    pairs = 0
    for (w, h, a), (_, _, b) in zip(images, images[1:]):
        rows = [y for y in range(h) if a[y * w * 3:(y + 1) * w * 3] != b[y * w * 3:(y + 1) * w * 3]]
        if rows:
            pairs += 1
            changed.update(rows)
    print(f"Captures : {len(images)} ; paires consécutives différentes : {pairs}"
          + (f" ; lignes PPM touchées : {sorted(changed)[:16]}" if changed else ""))

    if reference and images:
        x0, y0 = find_crop(images[-1], reference)
        bad_rows = collections.Counter()
        perfect = 0
        for image in images:
            bad = row_errors(image, reference, x0, y0)
            perfect += not bad
            bad_rows.update(f"{y}({dx})" for y, dx in bad.items())
        print(f"Référence test_compose (cadrage x={x0} y={y0}, lignes d'écran 0 à"
              f" {min(SCREEN_H, images[-1][1] - y0) - 1}) : {perfect}/{len(images)}"
              " captures identiques")
        if bad_rows:
            print("  lignes d'écran fausses (décalage qui les fait coïncider) et nombre de"
                  " captures : " + ", ".join(f"{k} ×{n}" for k, n in sorted(
                      bad_rows.items(), key=lambda kv: int(kv[0].split('(')[0]))[:24]))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--skip", type=int, default=30,
                        help="trames de démarrage ignorées (défaut 30)")
    parser.add_argument("--compose", help="exécutable test_compose")
    parser.add_argument("--scroll", nargs=2, type=int, metavar=("XA", "XB"))
    parser.add_argument("dirs", nargs="+")
    args = parser.parse_args()

    reference = None
    if args.compose and args.scroll:
        if os.access(args.compose, os.X_OK):
            with tempfile.TemporaryDirectory() as tmp:
                out = os.path.join(tmp, "ref.ppm")
                subprocess.run([args.compose, "--ppm", str(args.scroll[0]),
                                str(args.scroll[1]), "0", "0", out], check=True,
                               stdout=subprocess.DEVNULL)
                reference = load_ppm(out)
        else:
            print(f"{args.compose} absent (make test-host) : pas de comparaison"
                  " avec la référence", file=sys.stderr)
    for path in args.dirs:
        report(path, args, reference)


if __name__ == "__main__":
    main()
