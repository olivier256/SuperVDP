#include <stdint.h>

#define SCREEN_WIDTH 320
#define VDP_VBLANK 0x0008

static volatile uint16_t *const commPort =
    (volatile uint16_t *)0x00A15120;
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
    int direction = 1;

    for (;;) {
        waitVBlank();

        scrollA += direction;
        if (scrollA >= maxA) {
            scrollA = maxA;
            direction = -1;
        } else if (scrollA <= 0) {
            scrollA = 0;
            direction = 1;
        }
        const int scrollB = scaleScroll(scrollA);

        commPort[4] = (uint16_t)scrollA;
        commPort[5] = (uint16_t)scrollB;
        commPort[6] = 0;
        commPort[7] = 0;
    }
}
