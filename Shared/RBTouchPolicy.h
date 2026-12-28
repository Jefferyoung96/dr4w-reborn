#pragma once
#include <stdbool.h>

/* Canvas visuals are transparent to UIKit hit testing. Only native overlay
   controls (including existing text labels) keep the normal responder route. */
static inline bool RBTouchKeepsOverlayHit(bool separation, bool backgroundHit) {
    return !separation || !backgroundHit;
}

/* The host recognizer receives only a new Pencil contact on visible canvas;
   it never claims overlay controls or fingers, even with concurrent input. */
static inline bool RBTouchCanBeginPencil(bool pencil, bool inCanvas,
                                         bool overlayControl, bool active,
                                         bool alreadyTracking) {
    return pencil && inCanvas && !overlayControl && active && !alreadyTracking;
}
