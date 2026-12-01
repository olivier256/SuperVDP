#include "canvas.h"
#include "compose.h"
#include "framebuffer.h"
#include "hw32x.h"
#include "shared.h"
#include "supervdp.h"

#define SCREEN_HEIGHT 224
#define MAX_LINES 240

static Scene sharedScene;
static uint8_t lineShift[2][MAX_LINES];
static int screenLines;
static volatile const uint8_t *volatile shownShift;
static volatile int nextShiftLine;

static Scene readOnce(void) {
    Scene scene = {0};
    scene.hScrollA = (int16_t)commPortAsWord[COMM_HSCROLL_A];
    scene.hScrollB = (int16_t)commPortAsWord[COMM_HSCROLL_B];
    scene.vScrollA = (int16_t)commPortAsWord[COMM_VSCROLL_A];
    scene.vScrollB = (int16_t)commPortAsWord[COMM_VSCROLL_B];
    return scene;
}

static int sameScene(const Scene *a, const Scene *b) {
    return a->hScrollA == b->hScrollA && a->hScrollB == b->hScrollB &&
           a->vScrollA == b->vScrollA && a->vScrollB == b->vScrollB;
}

static Scene readScrollRegisters(void) {
    Scene previous = readOnce();
    for (;;) {
        const Scene current = readOnce();
        if (sameScene(&previous, &current))
            return current;
        previous = current;
    }
}

static void initVDP(void) {
    *bitmapModeRegister &= 0xFFFC;

    initLineTable(FB_PITCH, SCREEN_HEIGHT);
    swapFrameBuffer();
    initLineTable(FB_PITCH, SCREEN_HEIGHT);

    for (int i = 0; i < PALETTE_COLORS; i++)
        palette[i] = supervdp_content.palette[i];

    *bitmapModeRegister = (*bitmapModeRegister & 0xFFFC) | 1;
}

static void drawScene(const Scene *scene, int firstLine, int lineStep) {
    const SuperVdpContent *content = &supervdp_content;
    uint8_t *shifts = CACHE_THROUGH(&lineShift[scene->drawBuffer][0]);

    ComposeCost cost = {0};
    for (int y = firstLine; y < SCREEN_HEIGHT && y < MAX_LINES;
         y += lineStep) {
        shifts[y] = (uint8_t)compose_line(
            fb_offset(0, y), content->tiles, content->planeA,
            scene->hScrollA, scene->vScrollA + y, content->planeB,
            scene->hScrollB, scene->vScrollB + y, &cost);
    }
}

void canvasDraw(int firstLine, int lineStep) {
    const Scene scene = *SHARED(&sharedScene);
    drawScene(&scene, firstLine, lineStep);
}

void master_vint(void) {
    clearVerticalInterrupt();
    const int shown = (*frameBufferControlRegister & HW32X_FBCR_FS) ? 1 : 0;
    shownShift = CACHE_THROUGH(&lineShift[shown][0]);
    *screenShiftRegister = shownShift[0] & 1;
    nextShiftLine = 1;
}

void master_hint(void) {
    clearHorizontalInterrupt();
    const int line = nextShiftLine;
    if (line < screenLines) {
        *screenShiftRegister = shownShift[line] & 1;
        nextShiftLine = line + 1;
    }
}

void masterMain(void) {
    initVDP();

    screenLines = SCREEN_HEIGHT < MAX_LINES ? SCREEN_HEIGHT : MAX_LINES;
    shownShift = CACHE_THROUGH(&lineShift[0][0]);
    *horizontalInterruptCountRegister = 0;
    clearVerticalInterrupt();
    clearHorizontalInterrupt();
    *interruptMaskRegister |= HW32X_INTMASK_V | HW32X_INTMASK_H;

    uint32_t statusRegister;
    __asm__ volatile("stc sr, %0" : "=r"(statusRegister));
    statusRegister &= ~0xF0u;
    __asm__ volatile("ldc %0, sr" : : "r"(statusRegister) : "memory");

    uint16_t frame = 0;
    for (;;) {
        if (++frame == 0)
            frame = 1;

        Scene scene = readScrollRegisters();
        scene.drawBuffer =
            (*frameBufferControlRegister & HW32X_FBCR_FS) ? 0 : 1;

        *SHARED(&sharedScene) = scene;
        SHARED_BARRIER();
        commPortAsWord[COMM_FRAME] = frame;

        drawScene(&scene, 0, 2);

        while (commPortAsWord[COMM_SLAVE_DONE] != frame) {
        }

        swapFrameBuffer();
    }
}
