#include "framebuffer.h"

#include <stdint.h>

#if defined(__sh__)
#include "hw32x.h"
#else
#include "vdp.h"
#endif

/* Seule écriture directe par vdp_dram, et non comptée : le simulateur
   relit la table de lignes comme des mots de l'hôte (voir bigendian.h),
   alors que vdp_dram_write16() range les octets dans l'ordre du SH2.
   Elle n'est faite qu'une fois, à l'initialisation. */
void fb_init_line_table(int screenHeight) {
#if defined(__sh__)
    for (int y = 0; y < screenHeight; y++)
        frameBufferAsWord[y] =
            (uint16_t)((FB_LINE_TABLE_BYTES + y * FB_PITCH) / 2);
#else
    for (int y = 0; y < screenHeight; y++)
        vdp_dram[y] = (uint16_t)((FB_LINE_TABLE_BYTES + y * FB_PITCH) / 2);
#endif
}
