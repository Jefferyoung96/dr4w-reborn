#import "RBPencilGesture.h"
#import "ACEDrawingView.h"
#import "RBTouchPolicy.h"
#import "RBDiagnostics.h"
#import <UIKit/UIGestureRecognizerSubclass.h>

@interface RBPencilGesture () <UIGestureRecognizerDelegate>
@end

@implementation RBPencilGesture {
    __weak ACEDrawingView *_canvas;
    __weak UIView *_overlayView;
    UITouch *_pencilContact;
}

- (instancetype)initWithCanvas:(ACEDrawingView *)canvas overlayView:(UIView *)overlayView {
    if ((self = [super initWithTarget:nil action:NULL])) {
        _canvas = canvas;
        _overlayView = overlayView;
        self.delegate = self;
        self.allowedTouchTypes = @[@(UITouchTypePencil)];
        self.requiresExclusiveTouchType = NO;
        self.cancelsTouchesInView = YES;
        // Recognition begins on Pencil down; do not hold underlying touches.
        self.delaysTouchesBegan = NO;
        self.delaysTouchesEnded = NO;
    }
    return self;
}

- (BOOL)canReceivePencil:(UITouch *)touch {
    ACEDrawingView *canvas = _canvas;
    UIView *overlay = _overlayView;
    if (!canvas || !overlay || !self.view || !touch.view) return NO;
    BOOL active = canvas.window && overlay.window == canvas.window &&
        self.view.window == canvas.window && overlay.superview == self.view &&
        self.view.subviews.lastObject == overlay && !overlay.hidden && overlay.alpha > 0.01;
    BOOL inCanvas = CGRectContainsPoint(canvas.bounds, [touch locationInView:canvas]);
    BOOL control = touch.view == overlay || [touch.view isDescendantOfView:overlay];
    return RBTouchCanBeginPencil(touch.type == UITouchTypePencil, inCanvas, control,
                                active, _pencilContact != nil);
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    return [self canReceivePencil:touch];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (_pencilContact) return;
    for (UITouch *touch in touches) {
        if (![self canReceivePencil:touch]) continue;
        _pencilContact = touch;
        self.state = UIGestureRecognizerStateBegan;
        [_canvas rbBeginStrokeWithTouch:touch];
        return;
    }
    self.state = UIGestureRecognizerStateFailed;
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_pencilContact || ![touches containsObject:_pencilContact]) return;
    if (!_canvas.window || _overlayView.superview != self.view ||
        self.view.subviews.lastObject != _overlayView) {
        [_canvas rbCancelStroke];
        _pencilContact = nil;
        self.state = UIGestureRecognizerStateCancelled;
        return;
    }
    [_canvas rbMoveStrokeWithTouch:_pencilContact];
    self.state = UIGestureRecognizerStateChanged;
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_pencilContact || ![touches containsObject:_pencilContact]) return;
    [_canvas rbEndStrokeWithTouch:_pencilContact];
    _pencilContact = nil;
    self.state = UIGestureRecognizerStateEnded;
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_pencilContact || ![touches containsObject:_pencilContact]) return;
    [_canvas rbCancelStroke];
    _pencilContact = nil;
    self.state = UIGestureRecognizerStateCancelled;
}

- (void)reset {
    if (_pencilContact) [_canvas rbCancelStroke];
    _pencilContact = nil;
    [super reset];
}

// Prefer the annotation over competing Pencil gestures, without preventing
// finger-only recognizers or interrupting a gesture already in progress.
- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer *)other {
    if (!_pencilContact || ![other.allowedTouchTypes containsObject:@(UITouchTypePencil)]) return NO;
    if (other.state == UIGestureRecognizerStateBegan ||
        other.state == UIGestureRecognizerStateChanged) return NO;
    return [super canPreventGestureRecognizer:other];
}
- (BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer *)other {
    return NO;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return [other.allowedTouchTypes containsObject:@(UITouchTypeDirect)] &&
        ![other.allowedTouchTypes containsObject:@(UITouchTypePencil)];
}
@end

@implementation RBDirectTouchProbe {
    __weak UIView *_overlay;
    BOOL _sawHostFinger;
}
- (instancetype)initWithOverlayView:(UIView *)overlayView {
    if ((self = [super initWithTarget:nil action:NULL])) {
        _overlay = overlayView;
        self.allowedTouchTypes = @[@(UITouchTypeDirect)];
        self.requiresExclusiveTouchType = NO;
        self.cancelsTouchesInView = NO;
        self.delaysTouchesBegan = NO;
        self.delaysTouchesEnded = NO;
    }
    return self;
}
- (BOOL)sawHostFinger { return _sawHostFinger; }
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UIView *overlay = _overlay;
    for (UITouch *touch in touches) {
        if (!_sawHostFinger && overlay && touch.type == UITouchTypeDirect && touch.view &&
            touch.view != overlay && ![touch.view isDescendantOfView:overlay]) {
            _sawHostFinger = YES;
            RBDiagnostic(@"touch.host-direct", @"received=1");
        }
    }
    self.state = UIGestureRecognizerStateFailed;
}
- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer *)other { return NO; }
@end
