#include <stdint.h>

#include "comm.h"

#define SCREEN_WIDTH 320
#define VDP_VBLANK 0x0008

static volatile uint16_t *const commPortAsWord =
    (volatile uint16_t *)0x00A15120;
extern unsigned read_pad(unsigned player);

static volatile uint16_t *const vdpControlAsWord =
    (volatile uint16_t *)0x00C00004;
static volatile uint32_t *const vdpControlAsLong =
    (volatile uint32_t *)0x00C00004;
static volatile uint16_t *const vdpData =
    (volatile uint16_t *)0x00C00000;

static void initGenesisVDP(void) {
    *vdpControlAsWord = 0x8004;
    *vdpControlAsWord = 0x8144;
    *vdpControlAsWord = 0x8700;
    *vdpControlAsWord = 0x8C81;
    *vdpControlAsWord = 0x8F02;
    *vdpControlAsLong = 0xC0000000UL;
    *vdpData = 0x0000;
}

static int scaleScroll(int value) {
    int numerator = (value << 3) + (value << 1) + value + 7;
    int result = 0;
    while (numerator >= 14) {
        numerator -= 14;
        result++;
    }
    return result;
}

static int clampScroll(int value, int max) {
    return value < 0 ? 0 : (value > max ? max : value);
}

static void waitVBlank(void) {
    while (*vdpControlAsWord & VDP_VBLANK) {
    }
    while (!(*vdpControlAsWord & VDP_VBLANK)) {
    }
}

void genesis_main(void) {
    initGenesisVDP();

    int scrollA = 0;
    const int maxA = 768 - SCREEN_WIDTH;

    for (;;) {
        waitVBlank();

#ifdef AUTOPAD
        /* make AUTOPAD=0x08 : manette 1 simulée (octet SACBRLDU), pour
           mesurer sans y toucher ; 0x08 = Droite : la vue parcourt toute
           la course, de 0 à 448, un pixel par image. */
        const unsigned pad1 = (AUTOPAD) & COMM_PAD_MASK;
#else
        const unsigned pad1 = read_pad(0) & COMM_PAD_MASK;
#endif
        const unsigned pad2 = read_pad(1) & COMM_PAD_MASK;
        commPortAsWord[COMM_PAD1] = (uint16_t)pad1;
        commPortAsWord[COMM_PAD2] = (uint16_t)pad2;

        const int speed = (pad1 & COMM_PAD_C) ? 4 : 1;
        const int scrollStep =
            (pad1 & COMM_PAD_RIGHT) ? ((pad1 & COMM_PAD_LEFT) ? 0 : speed) :
            (pad1 & COMM_PAD_LEFT) ? -speed : 0;
        scrollA = clampScroll(scrollA + scrollStep, maxA);
        const int scrollB = scaleScroll(scrollA);

        commPortAsWord[COMM_HSCROLL_A] = (uint16_t)scrollA;
        commPortAsWord[COMM_HSCROLL_B] = (uint16_t)scrollB;
        commPortAsWord[COMM_VSCROLL_A] = 0;
        commPortAsWord[COMM_VSCROLL_B] = 0;
    }
}
