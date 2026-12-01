#ifndef KIT32X_COMM_H
#define KIT32X_COMM_H

/* COMM0 is also the Master startup handshake; after startup it carries P1. */
#define COMM_PAD1 0      /* 68000 -> SH2: P1 after startup */
#define COMM_FRAME 1     /* Master -> Slave: image to draw */
#define COMM_SLAVE_DONE 2 /* Slave -> Master: last completed image */
#define COMM_PAD2 3      /* 68000 -> SH2: P2 after startup */

/* COMM4-7 carry the four signed scroll values, sampled once per frame. */
#define COMM_HSCROLL_A 4
#define COMM_HSCROLL_B 5
#define COMM_VSCROLL_A 6
#define COMM_VSCROLL_B 7

/* read_pad() button layout in the low byte: SACBRLDU, 1 = pressed. */
#define COMM_PAD_MASK 0x00FF
#define COMM_PAD_UP 0x01
#define COMM_PAD_DOWN 0x02
#define COMM_PAD_LEFT 0x04
#define COMM_PAD_RIGHT 0x08
#define COMM_PAD_B 0x10
#define COMM_PAD_C 0x20
#define COMM_PAD_A 0x40
#define COMM_PAD_START 0x80

#endif
