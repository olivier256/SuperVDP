/* =========================================================================
   kit32x : démarrage des deux SH2 (début de l'image copiée en SDRAM).

   Le démarrage 32X copie l'image de la cartouche (ROM 10000h) en SDRAM
   (0600 0000h), règle le VBR de chaque CPU d'après l'en-tête MARS
   (Master : 0600 0000h, Slave : 0600 0120h), puis fait
   sauter les deux CPU en 0600 0240h : ici.

	 0000h  table de vecteurs du Master (72 vecteurs)
	 0120h  table de vecteurs du Slave  (72 vecteurs)
	 0240h  _start, commun aux deux CPU

   Poignée de main avec le BIOS SH2 et le 68000 (registres COMM) :
	 BIOS Master : écrit 'M_OK' avant de sauter ici
	 BIOS Slave  : attend 'M_OK', écrit 'S_OK', puis saute ici
	 68000       : attend 'M_OK', met FM à 1, attend que COMM0 change
	 Master      : efface la BSS, puis start_master() attend FM et 'S_OK'
	               et efface COMM0 pour libérer le Slave et le 68000
	 Slave       : start_slave() attend que COMM0 ne vaille plus 'M_OK',
	               puis efface COMM2-3
   Après l'amorçage, COMM0 et COMM3 portent les états des manettes 1 et 2 ;
   COMM4-7 restent réservés aux défilements.

   SR.I = 15 masque les interruptions au démarrage. Les vecteurs 69/70
   pointent vers les hooks H_INT/V_INT (acquittement par défaut) ; le Master
   peut les démasquer après son initialisation. Le canvas fournit
   start_master()/start_slave(), initLineTable() et les primitives
   matérielles ; le jeu fournit masterMain() et son rendu.
   ========================================================================= */

#define CONCAT2(a, b) a##b
#define CONCAT(a, b) CONCAT2(a, b)
#define SYMBOL(name) CONCAT(__USER_LABEL_PREFIX__, name)

	.section .vectors, "ax"

/* ---- Tables de vecteurs ------------------------------------------------
   Une exception (adresse impaire, instruction illégale...) mène à
   exception_halt : le CPU s'arrête là, ce qui se voit dans le débogueur
   de l'émulateur (PC sur exception_halt). */

	.macro VECTORS sp, hint, vint
	.long   SYMBOL(_start)          /* 0 : reset, PC */
	.long   \sp                     /* 1 : reset, SP */
	.long   SYMBOL(_start)          /* 2 : reset manuel, PC */
	.long   \sp                     /* 3 : reset manuel, SP */
	.rept   69 - 4
	.long   exception_halt
	.endr
	.long   \hint                   /* 69 : H_INT */
	.long   \vint                   /* 70 : V_INT */
	.long   exception_halt
	.endm

master_vectors:                         /* 0600 0000h */
	VECTORS 0x06040000, SYMBOL(master_hint), SYMBOL(master_vint)
slave_vectors:                          /* 0600 0120h */
	// TODO: INITIAL_SP	equ	$0603F800
	VECTORS 0x0603C000, SYMBOL(slave_hint), SYMBOL(slave_vint)

/* ---- Point d'entrée commun (0600 0240h) -------------------------------- */

	.global SYMBOL(_start)
SYMBOL(_start):
	mov     #0xF0, r0               /* SR.I = 15 : aucune interruption */
	ldc     r0, sr

	/*
	 * Restrictions sur le FRT (32X Hardware Manual, « Restrictions
	 * Concerning SH2 Interrupt »)
	 */
restrictions:
	mov.l   frt_base, r1            /* FFFF FE10h */
	mov     #1, r0
	mov.b   r0, @r1                 /* TIER : bit 0 toujours à 1 */
	mov     #0xE2, r0
	mov.b   r0, @(7, r1)            /* TOCR : OCRA, sortie 1 */
	mov     #0, r0
	mov.b   r0, @(4, r1)            /* OCRA = 0001h (deux octets) */
	mov     #1, r0
	mov.b   r0, @(5, r1)
	mov     #0, r0
	mov.b   r0, @(6, r1)            /* TCR */
	mov     #1, r0
	mov.b   r0, @(1, r1)            /* FTCSR : FRC remis à 0 sur OCRA */
	mov     #0, r0
	mov.b   r0, @(2, r1)            /* FRC = 0 */
	mov.b   r0, @(3, r1)

cache:
	mov.l   CCR, r1			// W1 W0 — CP TW OD ID CE
	mov     #0, r0
	mov.b   r0, @r1			// Disable Cache
	mov     #0x10, r0
	mov.b   r0, @r1			// Cache purge
	mov     #0x01, r0
	mov.b   r0, @r1			// Enable Cache, 4-way


	stc     vbr, r0
	mov.l	@(4,r0),r15		// Set VBR
	/*
	 * Dans la BootROM, on lit la valeur 2200 03E4h + 8*4 (CART)
	 * et on sette le VBR : 0600 0000h pour le Master,
	 * 0600 0120h pour le Slave
	 */
	tst     #0x20, r0
	bf      slave
	bra	master
	nop

	.balign	4
frt_base:       .long   0xFFFFFE10
CCR:            .long   0xFFFFFE92


/* ---- Master ------------------------------------------------------------ */

master:
clearBSS:
	mov.l   bss_start, r2
	mov.l   bss_end, r3
	cmp/hs  r3, r2
	bt      .bssCleared	// Si bss_end <= bss_start, on n'efface pas BSS
	mov     #0, r0
.loopBss:
	mov.l   r0, @r2
	add     #4, r2
	cmp/hs  r3, r2
	bf      .loopBss
.bssCleared:

	mov.l   start_master_addr, r0
	jsr     @r0
	nop
.LhaltMaster:
	bra     .LhaltMaster	// Si `start_master` revient,
	nop			// c'est une erreur qu'il faut bloquer

	.balign	4
bss_start:      .long   __bss_start	/* symboles du script sh2.ld */
bss_end:        .long   __bss_end
start_master_addr:
	.long   SYMBOL(start_master)

/* ---- Slave ------------------------------------------------------------- */

slave:
	mov.l   start_slave_addr, r0
	jsr     @r0
	nop
.LhaltSlave:
	bra	.LhaltSlave	// Si `slave_master` revient,
	nop			// c'est une erreur qu'il faut bloquer

	.balign	4
start_slave_addr:
	.long   SYMBOL(start_slave)



/* ---- Fonctions externes ------------------------------------------------- */


	.global SYMBOL(isMaster)
SYMBOL(isMaster):
	stc     vbr, r0
	mov.l   .Lmaster_vbr, r1
	cmp/eq  r1, r0
	movt    r0
	rts
	nop

	.balign	4
.Lmaster_vbr:
	.long   0x06000000




/* ---- Interruptions ------------------------------------------------------ */
exception_halt:
	bra     exception_halt
	nop
