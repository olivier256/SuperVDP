#ifndef SUPERVDP_H
#define SUPERVDP_H

#include <stdint.h>

#include "assets_types.h"

/* =========================================================================
   SuperVDP : moteur de deux plans de tiles pour la 32X.

   La 32X se conduit comme un VDP pour le 68000 :
   - le 68000 écrit les manettes dans COMM0/3 et les défilements dans
     COMM4 à 7 (voir comm.h) ;
   - les deux SH2 dessinent chaque image : plan A (devant, index 0
     transparent) sur plan B (derrière), une ligne sur deux chacun.

   Le canvas fournit les boucles Master et Slave. SuperVDP implémente
   masterMain(), canvasDraw() et les interruptions H/V du Master. Le jeu
   fournit le contenu (ci-dessous) et genesis_main() pour le 68000.
   ========================================================================= */

typedef struct {
    const Tileset *tiles;    /* jeu de tiles commun aux deux plans */
    const Tilemap *planeA;   /* devant ; index 0 transparent */
    const Tilemap *planeB;   /* derrière ; opaque */
    const uint16_t *palette; /* PALETTE_COLORS couleurs */
} SuperVdpContent;

/* Fourni par le programme : ce que SuperVDP affiche */
extern const SuperVdpContent supervdp_content;

#endif
