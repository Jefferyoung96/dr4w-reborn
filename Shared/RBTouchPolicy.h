#pragma once
#include <stdbool.h>

/* The host recognizer receives only a new Pencil contact on visible canvas;
   it never claims overlay controls or fingers, even with concurrent input. */
static inline bool RBTouchCanBeginPencil(bool pencil, bool inCanvas,
                                         bool overlayControl, bool active,
                                         bool alreadyTracking) {
    return pencil && inCanvas && !overlayControl && active && !alreadyTracking;
}

/* Use a normal key window if it is eligible. If the key is a transient
   non-content window (or nil), a single eligible normal window is safe.
   Never choose another content window behind an ineligible normal key. */
typedef enum { RBTouchHostNone, RBTouchHostKey, RBTouchHostOnly } RBTouchHostChoice;
static inline RBTouchHostChoice RBChooseTouchHost(bool normalKey, bool eligibleKey,
                                                  unsigned eligibleCount) {
    if (normalKey) return eligibleKey ? RBTouchHostKey : RBTouchHostNone;
    return eligibleCount == 1 ? RBTouchHostOnly : RBTouchHostNone;
}
