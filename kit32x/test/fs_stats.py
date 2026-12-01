"""Résume fs.log (BlastEm instrumenté) : échanges FS et ligne de fin du dessin.

Chaque « FS demande v=N » est l'écriture de FS par le Master : le dessin
de l'image est fini à la ligne N. Seuls les échanges validés au VBlank
servent à estimer la cadence; les échanges immédiats de démarrage sont exclus.
"""
import sys

vblanks = vblank_swaps = immediate_swaps = 0
requests = []
for line in open(sys.argv[1]):
    if line.startswith("VBLK debut"):
        vblanks += 1
    elif line.startswith("FS swap au VBlank"):
        vblank_swaps += 1
    elif line.startswith("FS swap immediat"):
        immediate_swaps += 1
    elif line.startswith("FS demande"):
        requests.append(int(line.split("v=")[1]))

print(f"VBlanks 32X : {vblanks}   échanges au VBlank : {vblank_swaps}   "
      f"immédiats : {immediate_swaps}")
if vblanks and vblank_swaps:
    print(f"cadence estimée (hypothèse 60 Hz) : "
          f"{60 * vblank_swaps / vblanks:.1f} images/s")
else:
    print("cadence : non mesurable (aucun échange au VBlank)")
if requests:
    tail = requests[len(requests) // 2:]   # ignorer le démarrage
    print(f"ligne de la demande d'échange (seconde moitié) : "
          f"min {min(tail)}, max {max(tail)}, moyenne {sum(tail) / len(tail):.0f}")
    print("  (une demande à la ligne 0 = le Master attendait la fin du VBlank)")
