#include "canvas.h"
#include "hw32x.h"

#define NO_IMAGE_YET 0
#define M_OK 0x4D5F4F4Bu
#define S_OK 0x535F4F4Bu

void initLineTable(uint16_t frameBufferWidth, uint16_t lines) {
    for (uint16_t y = 0; y < lines; y++)
        frameBufferAsWord[y] = (uint16_t)((LINE_TABLE_OFFSET + y * frameBufferWidth) / 2);
}

static void slaveFrames(void) {
    uint16_t previousFrame = NO_IMAGE_YET;

    for (;;) {
        uint16_t currentFrame;
        do {
            currentFrame = commPortAsWord[1];
        } while (currentFrame == previousFrame);

        barrier();
        canvasDraw(1, 2);
        barrier();

        commPortAsWord[2] = currentFrame;
        previousFrame = currentFrame;
    }
}

void start_master(void) {
    while ((*interruptMaskRegister & 0x8000u) == 0) {
        // Wait for FM to be set by start_genesis().
    }

    while (commPortAsLong[1] != S_OK) {
        // Wait for Slave readiness.
    }

    barrier();
    commPortAsLong[0] = 0;

    masterMain();
}

void start_slave(void) {
    while (commPortAsLong[0] == M_OK) {
        // Wait for Master initialization.
    }

    barrier();
    commPortAsLong[1] = 0;

    slaveFrames();
}

__attribute__((weak)) void master_vint(void) {
    clearVerticalInterrupt();
}

__attribute__((weak)) void master_hint(void) {
    clearHorizontalInterrupt();
}

__attribute__((weak)) void slave_vint(void) {
    clearVerticalInterrupt();
}

__attribute__((weak)) void slave_hint(void) {
    clearHorizontalInterrupt();
}
