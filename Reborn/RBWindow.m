#import "RBWindow.h"
#import "ACEDrawingLabelView.h"

@implementation RBWindow
// Legacy mode remains fully interactive (including SpringBoard).
@end

@implementation RBTouchThroughView

// Explicitly whitelist native overlay controls. Never let a drawing-engine
// background, decoration, or transparent wrapper accidentally claim a touch.
- (UIView *)interactiveHit:(CGPoint)point event:(UIEvent *)event {
    UIView *bar = self.toolbar;
    if (bar && !bar.hidden && bar.userInteractionEnabled && bar.alpha > 0.01) {
        UIView *hit = [bar hitTest:[bar convertPoint:point fromView:self] withEvent:event];
        if (hit) return hit;
    }
    for (UIView *child in [self.drawingCanvas.subviews reverseObjectEnumerator]) {
        if (![child isKindOfClass:ACEDrawingLabelView.class]) continue;
        UIView *hit = [child hitTest:[child convertPoint:point fromView:self] withEvent:event];
        if (hit) return hit;
    }
    return nil;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if (![super pointInside:point withEvent:event]) return NO;
    return [self interactiveHit:point event:event] != nil;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || !self.userInteractionEnabled || self.alpha <= 0.01 ||
        ![super pointInside:point withEvent:event]) return nil;
    return [self interactiveHit:point event:event];
}
@end
