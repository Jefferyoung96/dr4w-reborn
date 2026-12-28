#include <assert.h>
#include <stdio.h>
#include "RBTouchPolicy.h"

int main(void) {
    unsigned cases = 0;
    for (int separation = 0; separation < 2; separation++)
        for (int background = 0; background < 2; background++) {
            assert(RBTouchKeepsOverlayHit(separation, background) ==
                   (!separation || !background));
            cases++;
        }
    for (int pencil = 0; pencil < 2; pencil++)
        for (int inside = 0; inside < 2; inside++)
            for (int control = 0; control < 2; control++)
                for (int active = 0; active < 2; active++)
                    for (int tracking = 0; tracking < 2; tracking++) {
                        assert(RBTouchCanBeginPencil(pencil, inside, control, active, tracking) ==
                            (pencil && inside && !control && active && !tracking));
                        cases++;
                    }
    printf("Touch policy: %u cases passed\n", cases);
    return 0;
}
