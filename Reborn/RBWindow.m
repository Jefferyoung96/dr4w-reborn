#import "RBWindow.h"
#import "RBTouchPolicy.h"

@implementation RBWindow
// Legacy mode remains fully interactive (including SpringBoard).
@end

@implementation RBTouchThroughView
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    BOOL backgroundHit = hit == self || hit == self.drawingCanvas;
    return RBTouchKeepsOverlayHit(true, backgroundHit) ? hit : nil;
}
@end
