# Métriques de SuperVDP

Mesures du 2 décembre 2026, commit `c7551dd`. Démo de Chun-Li, plan A
768 × 224 devant plan B 672 × 224, deux SH2 (une ligne sur deux chacun).

## En bref

| | 60 Hz (NTSC) | 50 Hz (PAL) |
|---|---|---|
| Images par seconde, dans BlastEm | 60, sur toute la course | 50, sur toute la course |
| Durée du rendu, au pire (BlastEm) | ~202 lignes sur 262, 77 % de la trame | ~199 lignes sur 313, 64 % |
| Marge avant le VBlank, au pire (BlastEm) | 60 lignes | 114 lignes |
| Estimation du simulateur, au pire | 89 à 98 % d'une trame de 1/60 s | — |
| Écritures dans le frame buffer | 35 840 par image, 46,7 % du plafond du bus | idem |

Aucune image ratée après le démarrage, à aucune des 449 positions
(xA de 0 à 448). Sur une vraie 32X, la marge à 60 Hz se situe
probablement entre l'estimation du simulateur (2 à 11 %) et la mesure
de BlastEm (23 %) : BlastEm ne modélise peut-être pas tous les coûts
d'accès au bus. Pas encore vérifié sur le matériel.

## Mesure dans BlastEm

BlastEm 1.0.0 instrumenté, avec le correctif local des H_INT
(`kit32x/test/BLASTEM.md`). ROM `make AUTOPAD=0x08` : la manette 1
reste sur Droite, la vue parcourt les 449 positions, une par image.
550 trames émulées, sans fenêtre.

| | 60 Hz (`-r U`) | 50 Hz (`-r E`) |
|---|---|---|
| Positions de défilement parcourues | 449 | 449 |
| VBlanks / échanges de frame buffer | 551 / 539 | 551 / 542 |
| VBlanks sans échange | 1 à 14 (démarrage) | 1 à 11 (démarrage) |
| Fin du rendu, au pire | ligne 164 | ligne 110 |

Le rendu d'une image commence à l'échange, au début du VBlank
(ligne 224), et finit quand le Master demande l'échange suivant
(« FS demande » dans la trace). Durée = lignes restantes de la trame
+ ligne de fin. Elle ne dépend pas de la fréquence : ~200 lignes dans
les deux cas. Une ligne 163 isolée à 50 Hz est la première image après
le démarrage.

Pour refaire la mesure, depuis `bios/` :

```sh
make -C .. ICD=bios/ICD_MARS.BIN AUTOPAD=0x08
SDL_AUDIODRIVER=dummy BLASTEM_FS_LOG=1 BLASTEM_COMM_LOG=1 \
  ~/emu/instrumented/blastem-v1.0.0-hintwrap/blastem \
  -b 1100 -m 32x -r U ../SuperVDP-autopad.32x > /dev/null 2> /tmp/region-U.txt
grep '^FS demande' /tmp/region-U.txt | sed 's/.*v=//' | sort -n | uniq -c | tail -5
```

(`-b` compte chaque trame deux fois sans fenêtre : 1100 = 550 trames.
`-r E` pour 50 Hz.)

## Estimation du simulateur hôte (`make test-host`)

Cycles du Master par image : modèle de coûts mesuré sur le code SH2
(`tools/sh2cycles`), plus 17 920 écritures à 3 à 5 cycles, sur 384 000
cycles par trame de 1/60 s.

| Scénario | Dernière image | Pire image de la période |
|---|---|---|
| départ (xA = 0) | 74,7 à 84,1 % | 74,7 à 84,1 % |
| impair (xA = 37, xB = 29) | 80,4 à 89,8 % | 82,7 à 92,0 % |
| milieu (xA = 100, xB = 79) | 85,4 à 94,7 % | 86,3 à 95,7 % |
| bout (xA = 448, xB = 352) | 76,8 à 86,2 % | 88,8 à 98,2 % |

Le Slave est un peu en dessous (au pire 86,2 à 95,6 %). Verdict du
simulateur : 60 images/s dans tous les scénarios. La mesure de BlastEm
(77 %) est au bas de la fourchette.

## Justesse du rendu

- Moteur contre rendu de référence : 1 168 576 lignes vérifiées
  (609 872 avec décalage SFT), 0 échec.
- Simulateur complet (deux CPU, VBlank, 68000) : les 6 scénarios OK.
- BlastEm, vue fixe xA = 238 : image identique à la référence, sauf les
  2 lignes qui précèdent chaque changement de SFT (lecture tardive de
  SFT par BlastEm, voir `kit32x/test/BLASTEM.md`).

## Premier bilan (avant l'optimisation du code SH2)

Les chiffres ci-dessous datent d'avant la réécriture de `compose.c` pour
le SH2 ; ils ne sont plus à jour, gardés pour mémoire.

Oui, c'est bon : tous les tests passent. Les chiffres de cycles sont élevés, mais c'est attendu : depuis le patch 0002, ils reprennent les coûts mesurés sur le code SH2.

**1. Que le rendu soit juste.** Ce sont les lignes qui comptent le plus.
- `1168576 lignes verifiees, 0 echecs` : le moteur dessine exactement comme le rendu de référence.
- Les 5 `OK` : le simulateur complet (deux CPU, VBlank, 68000) produit les images attendues, octet pour octet.

**2. Le bus du VDP.** Ce chiffre est exact, et il est bon.
- 35 840 écritures par image, soit 46,7 % du plafond, quel que soit le défilement.
- Les écritures ne seront pas le problème.

**3. Le temps CPU.** C'est le chiffre à surveiller, et il est mauvais pour l'instant. Avec des écritures à 3 cycles :

| Scénario | Modèle + écritures | Images de 1/60 s |
|---|---|---|
| départ (xA = 0, pair) | 597 944 | 1,6 |
| impair (xA = 37, xB = 29) | 960 013 | 2,5 |
| pire image pendant le défilement (« max modèle », milieu) | ≈ 985 000 | 2,6 |

- Au-dessus de 100 %, on ne tient pas 60 images/s. On en est à 1,6 à 2,6 images de 1/60 s, soit 20 à 30 images/s sur une vraie 32X.
- L'écart entre les cas pair et impair montre que le chemin impair est le premier poste à réduire.
- La moyenne de `test_compose` (1 481 473 cycles pour les deux CPU, soit environ 740 000 par CPU) recoupe les 717 000 mesurés par le banc. Le modèle est cohérent.

**Un piège à éviter :** la fenêtre tourne à 60 images/s sur votre Mac, quoi qu'il arrive. Le simulateur ne ralentit pas pour imiter le SH2. Seules les statistiques disent ce que ferait la vraie machine.

**Un oubli de ma part :** la ligne de verdict (« dernière image : X image(s) de 1/60 s ») existe bien, mais `run_tests.sh` ne garde que trois lignes du journal, et elle n'en fait pas partie. Vous la trouverez dans `build/tests/*.log`, et avec `make stats`. Je corrigerai le filtre dans le prochain patch.

**Pour Docker, rien ne presse.** Le banc donnerait aujourd'hui les mêmes chiffres, puisque `cost.h` en sort. Il deviendra indispensable dès qu'on modifiera `compose.c` : à chaque optimisation, il mesure le nouveau code et recalcule les coûts. Vous pouvez lancer la construction de l'image ce soir pour qu'elle soit prête.

La suite logique est de réécrire le C pour le SH2, en commençant par le chemin impair et le découpage en segments, et de vérifier chaque étape avec le banc.
