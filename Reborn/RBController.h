#import <UIKit/UIKit.h>

@interface RBController : UIViewController
@property (nonatomic) BOOL separatesPencilTouches;
- (void)attachPencilRecognizerToHost:(UIView *)host;
- (void)detachPencilRecognizer;
- (void)dismissOwnedPresentation;
@end
