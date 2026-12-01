"""Résume fs.log (BlastEm instrumenté) : échanges FS et ligne de fin du dessin.

Chaque « FS demande v=N » est l'écriture de FS par le Master : le dessin
de l'image est fini à la ligne N. Seuls les échanges validés au VBlank
servent à estimer la cadence; les échanges immédiats de démarrage sont exclus.
"""
import sys

vblanks = vblank_swaps = immediate_swaps = 0
vblank_index = -1
swap_vblank_indices = []
requests = []
for line in open(sys.argv[1]):
    if line.startswith("VBLK debut"):
        vblanks += 1
        vblank_index += 1
    elif line.startswith("FS swap au VBlank"):
        vblank_swaps += 1
        swap_vblank_indices.append(vblank_index)
    elif line.startswith("FS swap immediat"):
        immediate_swaps += 1
    elif line.startswith("FS demande"):
        requests.append(int(line.split("v=")[1]))

print(f"VBlanks 32X : {vblanks}   échanges au VBlank : {vblank_swaps}   "
      f"immédiats : {immediate_swaps}")
swap_intervals = [
    later - earlier
    for earlier, later in zip(swap_vblank_indices, swap_vblank_indices[1:])
]
if swap_intervals:
    print("cadence soutenue (VBlanks par échange, démarrage exclu) : "
          f"min {min(swap_intervals)}, max {max(swap_intervals)}, "
          f"moyenne {sum(swap_intervals) / len(swap_intervals):.2f}")
elif vblank_swaps:
    print("cadence soutenue : non mesurable (moins de deux échanges au VBlank)")
else:
    print("cadence : non mesurable (aucun échange au VBlank)")
if requests:
    tail = requests[len(requests) // 2:]   # ignorer le démarrage
    print(f"ligne de la demande d'échange (seconde moitié) : "
          f"min {min(tail)}, max {max(tail)}, moyenne {sum(tail) / len(tail):.0f}")
    print("  (une demande à la ligne 0 = le Master attendait la fin du VBlank)")
