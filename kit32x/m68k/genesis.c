#include <stdint.h>

#define M_OK 0x4D5F4F4BUL

/*
 * `FM - - - - - - -   REN - - - - - RES ADEN`
 *
 * `FM`: VDP Access Authorization
 *	- `0`: MD (Initial value)
 *	- `1`: SH2
 */
volatile uint16_t *const adapterControlRegister = (volatile uint16_t *)0x00A15100;

/* Comm Port seen as a 4 32-bits long words array */
static volatile uint32_t *const commPortAsLong = (volatile uint32_t *)0x00A15120;

extern void init_pad(void);

/* Implemented by the game's 68000 code. */
extern void genesis_main(void);

void start_genesis(void) {

    init_pad();

    while (commPortAsLong[0] != M_OK) {
        // Wait for Master ready
    }

    *adapterControlRegister |= 0x8000; // Give VDP access to SH2

    while (commPortAsLong[0] == M_OK) {
        // Wait for Master started
    }

    genesis_main();
}
