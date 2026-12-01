#ifndef HW32X_H
#define HW32X_H

#include <stdbool.h>
#include <stdint.h>

#include "comm.h"

/**
 * `barrier()` est une barrière du compilateur : elle interdit à `gcc` de
 * réordonner les accès mémoire de part et d'autre.
 * @see https://docs.kernel.org/core-api/wrappers/memory-barriers.html
 */
#define barrier() __asm__ volatile("" ::: "memory")

/* ----- Hardware ---------------------------------------------------------- */
#define CACHE_THROUGH(p) ((__typeof__(p))((uintptr_t)(p) | 0x20000000u))

/**
 * @brief Indicates whether the current SH2 is the Master CPU. Set by `crt0.S`
 * @return `true` if the current CPU is the Master CPU, `false` otherwise.
 */
bool isMaster(void);

#define SCREEN_WIDTH 320

/* ---- Système ------------------------------------------------------------ */

/*
 * `FM - - - - - ADEN CART   HEN - - - V H CMD PWM`
 */
static volatile uint16_t *const interruptMaskRegister = (volatile uint16_t *)0x20004000;

/* Comm Port seen as a 16 byte array */
static volatile uint8_t *const commPortAsByte = (volatile uint8_t *)0x20004020;
/* Comm Port seen as a 8 16-bits words array */
static volatile uint16_t *const commPortAsWord = (volatile uint16_t *)0x20004020;
/* Comm Port seen as a 4 32-bits long words array */
static volatile uint32_t *const commPortAsLong = (volatile uint32_t *)0x20004020;

/*
 * `PAL - - - - - - -   PRI 240 - - - - M1 M0`
 */
static volatile uint16_t *const bitmapModeRegister = (volatile uint16_t *)0x20004100;

/*
 * `VBLK HBLK PEN - - - - -   - - - - - - FEN FS`
 */
static volatile uint16_t *const frameBufferControlRegister = (volatile uint16_t *)0x2000410A;
static volatile uint16_t *const screenShiftRegister = (volatile uint16_t *)0x20004102;
static volatile uint16_t *const palette = (volatile uint16_t *)0x20004200;
static volatile uint16_t *const horizontalInterruptCountRegister =
    (volatile uint16_t *)0x20004004;
static volatile uint16_t *const verticalInterruptClearRegister =
    (volatile uint16_t *)0x20004016;
static volatile uint16_t *const horizontalInterruptClearRegister =
    (volatile uint16_t *)0x20004018;

#define HW32X_FBCR_VBLK 0x8000
#define HW32X_FBCR_HBLK 0x4000
#define HW32X_FBCR_FS 0x0001
#define HW32X_INTMASK_H 0x0004
#define HW32X_INTMASK_V 0x0008

static inline void clearVerticalInterrupt(void) {
    *verticalInterruptClearRegister = 0;
}

static inline void clearHorizontalInterrupt(void) {
    *horizontalInterruptClearRegister = 0;
}

/* ---- Frame buffer --------------------------------------------------- */

/*
 * Swapping the Frame Buffer is allowed during V Blank (VBLK = 1) or
 * when in the blank mode. However, writing the FS bit is always allowed,
 * and when written during display, swapping is done at the next V Blank.
 * With respect to read, the value, which indicates DRAM during display
 * until the next V Blank, is returned.
 * When having swapped the Frame Buffer, be sure to access the Frame
 * Buffer after confirming that VBLK = 1 or FS bit has changed.
 */
static inline void swapFrameBuffer(void) {
    const uint16_t newFS = (uint16_t)((*frameBufferControlRegister ^ 1) & 1);

    // Toggle FS, resets FEN (ie, Frame Buffer access approved)
    *frameBufferControlRegister = newFS;

    // Wait for newFS to be acknowledged
    while ((*frameBufferControlRegister & 1) != newFS) {
        ;
    }
}

/* Le frame buffer de dessin commence par la table de lignes : un mot par
   ligne, l'adresse (en mots) de ses pixels. initLineTable() la remplit
   d'après la largeur et le nombre de lignes choisis par le jeu. */
#define LINE_TABLE_OFFSET 512

static volatile uint8_t *const frameBufferAsByte = (volatile uint8_t *)0x24000000;
static volatile uint16_t *const frameBufferAsWord = (volatile uint16_t *)0x24000000;
static volatile uint8_t *const overwriteAsByte = (volatile uint8_t *)0x24020000;
static volatile uint16_t *const overwriteAsWord = (volatile uint16_t *)0x24020000;

// `inline` pour éviter d'avoir un "defined but not used" à la compilation
/**
 * @return l'adresse du pixel (x, y) en octets.
 */
static inline uint32_t getPixelAddr(uint16_t frameBufferWidth, int x, int y) {
    return (uint32_t)(LINE_TABLE_OFFSET + y * frameBufferWidth + x);
}

/* ---- Manette ---------------------------------------------------------
     État transmis par le 68000, 1 = appuyé. */

#define HW_PAD_UP COMM_PAD_UP
#define HW_PAD_DOWN COMM_PAD_DOWN
#define HW_PAD_LEFT COMM_PAD_LEFT
#define HW_PAD_RIGHT COMM_PAD_RIGHT
#define HW_PAD_B COMM_PAD_B
#define HW_PAD_C COMM_PAD_C
#define HW_PAD_A COMM_PAD_A
#define HW_PAD_START COMM_PAD_START

/* ---- Fonctions (hw32x.c) ---------------------------------------------- */

#endif
