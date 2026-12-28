#include <assert.h>
#include <stdio.h>
#include "RBTouchPolicy.h"

int main(void) {
    unsigned cases = 0;
    // Non-content key (including nil / floating overlay): use only one candidate.
    assert(RBChooseTouchHost(false, false, 0) == RBTouchHostNone); cases++;
    assert(RBChooseTouchHost(false, false, 1) == RBTouchHostOnly); cases++;
    assert(RBChooseTouchHost(false, false, 2) == RBTouchHostNone); cases++;
    // Eligible content key wins, even if multiple normal windows exist.
    assert(RBChooseTouchHost(true, true, 1) == RBTouchHostKey); cases++;
    assert(RBChooseTouchHost(true, true, 2) == RBTouchHostKey); cases++;
    // Never choose content behind a native modal / ineligible normal key.
    assert(RBChooseTouchHost(true, false, 0) == RBTouchHostNone); cases++;
    assert(RBChooseTouchHost(true, false, 1) == RBTouchHostNone); cases++;
    assert(RBChooseTouchHost(true, false, 2) == RBTouchHostNone); cases++;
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
