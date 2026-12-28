#import <UIKit/UIKit.h>

BOOL RBIsSpringBoard(void);
CGRect RBHostBounds(void);

@interface RBManager : NSObject

+ (instancetype)shared;

- (BOOL)isShowing;
- (BOOL)isUsingTouchSeparation;
- (void)toggle;
- (void)present;
- (void)retryTouchSeparation;
- (void)dismiss;
- (void)layoutForCurrentHost;

@end
