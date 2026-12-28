#import <UIKit/UIKit.h>

@interface RBWindow : UIWindow
@end

// Used only for the same-window experimental drawing mode. Empty canvas
// regions never participate in hit testing, regardless of UIEvent contents.
@interface RBTouchThroughView : UIView
@property (nonatomic, weak) UIView *drawingCanvas;
@property (nonatomic, weak) UIView *toolbar;
@end
