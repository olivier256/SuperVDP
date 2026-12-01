# BlastEm et SuperVDP

État au 1er décembre 2026. À relire avant de reprendre un problème
d'affichage 32X dans BlastEm.

## Les BlastEm installés

| Exécutable | Base | Sert à |
|---|---|---|
| `~/emu/head/blastem-94c025a492d3/blastem` | HEAD de Michael Pavone (révision 94c025a492d3) + `blastem-1.0.0-hint-wrap.patch` | Jouer, regarder : le plus proche de la vraie 32X |
| `~/emu/instrumented/blastem-v1.0.0-hintwrap/blastem` | 1.0.0 + instrumentation + correctif du reset SH2 + `blastem-1.0.0-hint-wrap.patch` | Déboguer : traces et captures (`run_rom.sh`) |
| `~/emu/instrumented/blastem-v1.0.0/blastem` | 1.0.0 + instrumentation + correctif du reset SH2 | Comparaison « avant » du test A/B |
| `/opt/homebrew/bin/blastem` | 1.0.0 officielle de Homebrew | À éviter pour la 32X : bug du reset SH2 sur ARM |

Pour les traces : `BLASTEM=~/emu/instrumented/blastem-v1.0.0-hintwrap/blastem BIOS=bios kit32x/test/run_rom.sh SuperVDP.32x 120 /tmp/trace 1`

## Ce qu'on a trouvé (H_INT et SFT)

Symptôme : écran immobile, quelques lignes vers le milieu de l'écran
scintillent (vue scrollA = 238). Cause : SuperVDP change le décalage
d'écran (SFT) ligne par ligne depuis H_INT, et indexe sa table en
comptant les H_INT.

**Dans la ROM** (corrigé, commit « master_hint : ne compter que les H_INT
de ligne affichée ») : la H_INT de la ligne -1, avant la ligne 0,
consommait `lineShift[1]`. `master_hint` ignore désormais toute H_INT
hors du HBlank d'une ligne affichée (VBLK = 1 ou HBLK = 0).

**Dans BlastEm** (signalé à Michael Pavone le 1er décembre 2026, rapport :
https://claude.ai/artifact/VU3Eiq1zv5ENxGrX8ukAac) :
1. `s32x_cycles_to_hint()`, dernière ligne de la trame après HBLANK_START :
   délai négatif, H_INT reprise en boucle jusqu'à la ligne 0.
2. Même fonction, `hcounter == HBLANK_START` : délai d'une ligne trop
   court, H_INT parasite en ligne 311.
3. SFT lu à la composition de la ligne L, pendant la ligne L+1 : deux
   lignes de retard, et une course avec l'écriture suivante. Question
   posée à Michael : à quel moment le vrai matériel lit-il SFT ?
   Conséquence actuelle : autour de chaque changement de SFT, 2 lignes
   décalées d'un pixel, l'une peut scintiller. Rien à corriger dans la ROM.
4. En passant : condition `!a == b == c` toujours fausse dans la boucle de
   rattrapage H_INT de `s32x_video_run()`.

Michael n'accepte pas de patch dans le cœur de l'émulation : on lui
envoie des analyses et des ROM de test, pas de code.

`blastem-1.0.0-hint-wrap.patch` corrige 1 et 2 localement. Il s'applique
aussi à la révision 94c025a492d3 (code identique, décalé de 2 lignes).

## Vérifier

`kit32x/test/hint_wrap_ab.sh` construit une ROM à vue fixe (scrollA = 238
par défaut), la lance dans les deux BlastEm instrumentés et résume avec
`sft_frames.py`. Résultat attendu avec la ROM actuelle, pour A comme
pour B : un seul motif SFT, aucune ligne fausse sauf les 2 du point 3.
A montre encore 4 à 6 H_INT pendant le VBlank (ignorées par la ROM),
B exactement 1.

## À faire plus tard

- **Quand Michael publie sa correction** (points 1 et 2) : installer sa
  version, la passer à la place de B dans `hint_wrap_ab.sh` (variable
  `FIX_DIR`) ou la regarder à l'écran, puis supprimer `~/emu/head`.
- **S'il répond sur le point 3** : noter ici le comportement du matériel ;
  si la ROM doit changer, refaire le test A/B.
- **Un seul BlastEm pour tout** : appliquer les patchs d'instrumentation
  (`blastem-1.0.0-instrumentation.patch`, `blastem-1.0.0-sft.patch`) sur
  HEAD. Ils ont été écrits pour la 1.0.0 : essayer d'abord
  `patch -p1 --dry-run < …` et adapter les morceaux refusés. Le
  correctif du reset SH2 n'est plus utile sur HEAD.
