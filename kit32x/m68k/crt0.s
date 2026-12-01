| =========================================================================
| kit32x : programme 68000 de la cartouche (GNU as, m68k).
|
| Rôle du 68000 : démarrer la 32X, donner le VDP 32X aux SH2, initialiser
| les deux ports manette et appeler le genesis_main() du jeu après la
| synchronisation. Les routines init_pad/read_pad sont disponibles au jeu.
|
| Carte de la ROM :
|   000000h  vecteurs 68000, en-tête Mega Drive (100h)
|   000200h  table de sauts (la ROM de vecteurs 32X saute ici + 6 x n)
|   0003C0h  en-tête MARS : où trouver l'image SH2, où la copier
|   0003F0h  ICD : programme de démarrage et de sécurité 32X (Sega),
|            1040 octets (icd_mars.bin, non fourni avec le kit)
|   000800h  suite du programme 68000
|   010000h  image SH2 (sh2/sh2.ld)
|
| Après l'ICD, la cartouche n'est plus en 000000h mais en 880000h : tout
| le code ci-dessous n'utilise que des branchements relatifs (bra, bsr,
| bcc) pour les appels internes. Le C emploie -mpcrel et réserve les
| adresses absolues aux registres matériels.
|
| Donnés par le Makefile (--defsym) : SH2_SIZE (taille de l'image SH2,
| multiple de 4), ROM_SIZE, et en option AUTOPAD. Le nom du jeu vient de
| title.inc, écrit par le Makefile (variable TITLE).
| =========================================================================

        .equ    CART,       0x880000    | la cartouche, vue après l'ICD

		.equ	MARS,		0x4D415253

        .text
        .org    0

| ---- Vecteurs 68000 ------------------------------------------------------
| Au reset, la cartouche est encore en 000000h : PC = boot. Ensuite, la
| ROM de vecteurs 32X remplace ces vecteurs par la table de sauts (200h).

        .long   0x01000000              | SSP
        .long   boot                    | PC
        .rept   62
        .long   CART+exception_rte
        .endr

| ---- En-tête Mega Drive --------------------------------------------------

        .org    0x100
        .ascii  "SEGA 32X        "      | Console
        .ascii  "(C)KIT  2026.NOV"      | Copyright
        .include "title.inc"            | Domestique et étranger (2 x 48)
        .ascii  "GM MK-0000 -00"        | Numéro de série
        .word   0                       | Somme de contrôle (non vérifiée)
        .ascii  "J               "      | Entrées-sorties : manette
        .long   0, ROM_SIZE-1           | ROM
        .long   0xFF0000, 0xFFFFFF      | RAM
        .ascii  "            "          | Modem (12)
        .ascii  "                                                    " | Mémo (52)
        .ascii  "JUE             "      | Pays

| ---- Table de sauts ------------------------------------------------------
| Entrée 0 : reset ; les autres : exceptions et interruptions, inutilisées
| (SR = 2700h, tout masqué).

        .org    0x200
        jmp     CART+icd
        .rept   63
        jmp     CART+exception_rte
        .endr

boot:
        cmp.l   #MARS, 0xA130EC   | 'MARS' : 32X présente ?
        bne.w   no_32x
        bra.w   icd

| ---- En-tête MARS --------------------------------------------------------

        .org    0x3C0
        .ascii  "MARS CHECK MODE "      | Nom du module
        .long   0                       | Version
        .long   0x10000                 | Source : image SH2 dans la ROM
        .long   0                       | Destination : début de la SDRAM
        .long   SH2_SIZE                | Taille
        .long   0x06000240              | PC de départ du Master
        .long   0x06000240              | PC de départ du Slave
        .long   0x06000000              | VBR du Master
        .long   0x06000120              | VBR du Slave

| ---- ICD (Sega), 1040 octets ---------------------------------------------
| La cartouche embarque l'ICD complet a 0x3F0 ; le BIOS SH2 compare
| ses 1024 derniers octets, a partir de 0x400.

        .org    0x3F0
icd:
        .incbin "icd_mars.bin"
        .if     . - icd - 1040
        .error  "icd_mars.bin doit faire 1040 octets"
        .endif

| L'ICD revient ici : retenue à 0 si la 32X a démarré
        bcc.w   init_32x

no_32x:
        bra.s   no_32x

exception_rte:
        rte

| ---- Démarrage -----------------------------------------------------------

init_32x:
        move.w  #0x2700, %sr           | Disable interrupts
        bsr.w   start_genesis          | Bootstrap C
