#import <UIKit/UIKit.h>
@class ACEDrawingView;

@interface RBPencilGesture : UIGestureRecognizer
- (instancetype)initWithCanvas:(ACEDrawingView *)canvas
                    overlayView:(UIView *)overlayView;
@end
