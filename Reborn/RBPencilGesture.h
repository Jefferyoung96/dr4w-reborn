#import <UIKit/UIKit.h>
@class ACEDrawingView;

@interface RBPencilGesture : UIGestureRecognizer
- (instancetype)initWithCanvas:(ACEDrawingView *)canvas
                    overlayView:(UIView *)overlayView;
@end

// Passive, per-session routing probe. It fails immediately without claiming or
// delaying a direct touch; stores only whether one reached the host subtree.
@interface RBDirectTouchProbe : UIGestureRecognizer
@property (nonatomic, readonly) BOOL sawHostFinger;
- (instancetype)initWithOverlayView:(UIView *)overlayView;
@end
