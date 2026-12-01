        .equ    CTRL1,      0xA10009
        .equ    DATA1,      0xA10003
        .equ    CTRL2,      0xA1000B
        .equ    DATA2,      0xA10005
        .equ    Z80_BUSREQ, 0xA11100

        .text

| Manette 1 et 2 : TH (PD6) en sortie, les autres lignes en entrée
.globl  init_pad
init_pad:
        move.w  #0x100, Z80_BUSREQ
        move.b  #0x40, CTRL1
        move.b  #0x40, DATA1            | TH haut au repos, manette 1
        move.b  #0x40, CTRL2
        move.b  #0x40, DATA2            | TH haut au repos, manette 2
        move.w  #0, Z80_BUSREQ
        rts

| Lit une manette (3 boutons)
| Entrée : d0.l = 0 pour P1, 1 pour P2
| Sortie : d0.w = SACBRLDU, 1 = appuyé
.globl  read_pad
read_pad:
        move.l  4(%sp), %d0
        lea     DATA1, %a0
        tst.w   %d0
        beq.s   1f
        lea     DATA2, %a0
1:
        move.w  #0x100, Z80_BUSREQ
        move.b  #0x40, (%a0)            | TH haut
        nop
        nop
        move.b  (%a0), %d0              | ?1CBRLDU
        move.b  #0x00, (%a0)            | TH bas
        nop
        nop
        move.b  (%a0), %d1              | ?0SA00DU
        move.b  #0x40, (%a0)            | TH haut au repos
        move.w  #0, Z80_BUSREQ

        andi.w  #0x3F, %d0              | 00CBRLDU
        andi.w  #0x30, %d1              | 00SA0000
        lsl.w   #2, %d1                 | SA000000
        or.w    %d1, %d0                | SACBRLDU
        not.b   %d0                     | 1 = appuyé
        rts
