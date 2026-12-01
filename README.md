# SuperVDP

Moteur de tiles pour Sega 32X : deux plans 16 × 16 qui défilent
indépendamment. Le plan A (index 0 transparent) est composé devant le plan
B. Les deux SH2 partagent le rendu, une ligne sur deux ; le 68000 met à jour
les défilements par les registres COMM.

Le projet reste autonome, avec son propre dépôt. Son code console reprend
l'architecture de canvas32x : sources classées par processeur, démarrage et
primitives matérielles dans `kit32x/`.

## Compiler et vérifier

`icd_mars.bin` et les BIOS 32X ne sont pas inclus. Le premier est nécessaire
à la construction de la ROM :

```sh
make ICD=/chemin/vers/icd_mars.bin
make test-host
```

`test-host` exécute le moteur contre son rendu de référence et lance le
simulateur headless. Pour tester la ROM dans BlastEm instrumenté, renseigner
les BIOS et l'exécutable BlastEm :

```sh
ICD=/chemin/vers/icd_mars.bin make
DYLD_FRAMEWORK_PATH=/chemin/vers/Frameworks \
BLASTEM=/chemin/vers/BlastEm BIOS=/chemin/vers/BIOS \
make test-rom
```

`make test` exécute les tests hôte puis le test ROM. Le kit choisit les
chaînes `sh-elf` et `m68k-elf` sous `~/opt/cross/bin` si elles existent.
`ROM_SIZE`, `TITLE`, `AUTOPAD` et `SUPERVDP_ASM` sont configurables dans
`Makefile`.

## Démo

Le décor de Chun-Li comporte la Muraille et le sol sur le plan A
(768 × 224), devant les montagnes du plan B (672 × 224). La manette 1
déplace la vue ; maintenir C accélère le défilement. Les plans atteignent
ensemble leur fin : `xB = round(xA × 11 / 14)`.

Les images BMP indexées et le manifeste sont dans `demo/assets/`. `make`
les convertit en tables de tiles dédupliquées, classes de lignes et
changements de classe avec `tools/bmp2c.c`.

## Moteur

`src/sh2/compose.c` compose chaque ligne par segments, sans tampon : les
parties transparentes copient B, les opaques copient A, et seules les
parties mixtes fusionnent pixel par pixel. Les écritures dans le frame
buffer sont des mots alignés de 16 bits. L'algorithme choisit aussi le
décalage SFT du VDP ligne par ligne afin de réduire les lectures de pixels
à source impaire. Le Master applique ces décalages avec V_INT et H_INT.
L'option `SUPERVDP_ASM=1` utilise `src/sh2/merge_sh2.S` pour la fusion.

## Organisation

| Chemin | Rôle |
|---|---|
| `src/sh2/` | Canvas et moteur SH2, données de démo, composition |
| `src/m68k/` | Programme 68000 de la démo |
| `kit32x/sh2/`, `kit32x/m68k/` | Démarrage, interruptions et bibliothèque matérielle |
| `demo/assets/` | Images et manifeste |
| `tests/simulator/` | Simulateur hôte 32X et programme de démo hôte |
| `tests/host_runtime.c` | Adaptation du moteur au simulateur |
| `tests/` | Référence de composition et scénarios de tests hôte |
| `tools/sh2cycles/` | Banc SH2 qui mesure et étalonne le modèle de coûts |

SuperVDP est publié sous licence MIT. Copyright © 2026 Olivier BROSSERON.
