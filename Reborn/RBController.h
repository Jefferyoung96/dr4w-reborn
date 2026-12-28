#import <UIKit/UIKit.h>

@interface RBController : UIViewController
@property (nonatomic) BOOL separatesPencilTouches;
@property (nonatomic, copy) NSString *routingStatus;
- (void)attachPencilRecognizerToHost:(UIView *)host;
- (void)detachPencilRecognizer;
- (void)dismissOwnedPresentation;
@end
