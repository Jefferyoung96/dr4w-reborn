const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const source = f => readFileSync(join(__dirname, '..', f), 'utf8');

test('canvas background is rejected at pointInside and hitTest; only whitelisted controls hit', () => {
  const s = source('Reborn/RBWindow.m');
  assert.match(s, /self.toolbar/);
  assert.match(s, /\[bar hitTest:/);
  assert.match(s, /ACEDrawingLabelView.class/);
  assert.match(s, /pointInside:[\s\S]*?interactiveHit:point event:event\] != nil/);
  assert.match(s, /- \(UIView \*\)hitTest:[\s\S]*?return \[self interactiveHit:point event:event\]/);
  assert.doesNotMatch(s, /allTouches|sendEvent|UIEvent.*type|\[super hitTest:/);
  const c = source('Reborn/RBController.m');
  assert.match(c, /\(\(RBTouchThroughView \*\)self.view\).toolbar = _bar/);
});
test('only a visible in-canvas Pencil starts drawing, never an overlay control', () => {
  const s = source('Reborn/RBPencilGesture.m');
  assert.match(s, /allowedTouchTypes = @\[@\(UITouchTypePencil\)\]/);
  assert.match(s, /shouldReceiveTouch:[\s\S]*?canReceivePencil:touch/);
  assert.match(s, /CGRectContainsPoint\(canvas.bounds/);
  assert.match(s, /self.view.subviews.lastObject == overlay/);
  assert.match(s, /touch.type == UITouchTypePencil, inCanvas, control/);
  assert.match(s, /_pencilContact != nil/);
  assert.match(s, /self.state = UIGestureRecognizerStateBegan;\s*\[_canvas rbBeginStrokeWithTouch:touch\]/);
  assert.match(s, /cancelsTouchesInView = YES/);
  assert.match(s, /delaysTouchesBegan = NO/);
  assert.match(s, /delaysTouchesEnded = NO/);
  assert.match(s, /requiresExclusiveTouchType = NO/);
});
test('Pencil continuation is tied to the claimed contact; cancellation resets the engine', () => {
  const s = source('Reborn/RBPencilGesture.m');
  for (const phase of ['Moved', 'Ended', 'Cancelled']) {
    const start = s.indexOf('- (void)touches'+phase);
    assert.match(s.slice(start,start+500), /containsObject:_pencilContact/);
  }
  assert.match(s, /- \(void\)reset[\s\S]*?rbCancelStroke[\s\S]*?_pencilContact = nil/);
  assert.match(s, /if \(!_pencilContact \|\| !\[other.allowedTouchTypes containsObject:@\(UITouchTypePencil\)\]\) return NO/);
  assert.match(s, /other.state == UIGestureRecognizerStateChanged\) return NO/);
  assert.doesNotMatch(s, /IOHID|sendEvent|performSelector|method_exchangeImplementations/);
});
test('same window mode is opt-in, with the original window as fallback', () => {
  const s = source('Reborn/RBManager.m');
  assert.match(s, /!RBIsSpringBoard\(\) && RBSettingBool\(@"touchSeparationEnabled", NO\)/);
  assert.match(s, /\[parent addChildViewController:controller\]/);
  assert.match(s, /\[parent.view addSubview:controller.view\]/);
  assert.match(s, /\[controller attachPencilRecognizerToHost:parent.view\]/);
  assert.match(s, /if \(\[self presentEmbeddedForScene:scene\]\) return;/);
  assert.match(s, /\[w makeKeyAndVisible\]/);
  assert.match(s, /RBChooseTouchHost\(normalKey, eligibleKey, eligibleCount\)/);
  assert.match(s, /root.presentedViewController/);
});
test('dismissal, mode disable, and scene loss detach the recognizer and containment', () => {
  const s = source('Reborn/RBManager.m');
  assert.match(s, /\[controller detachPencilRecognizer\]/);
  assert.match(s, /\[controller.view removeFromSuperview\]/);
  assert.match(s, /\[controller removeFromParentViewController\]/);
  assert.match(s, /closeIfSeparationDisabled[\s\S]*?RBSettingBool\(@"touchSeparationEnabled", NO\)/);
  assert.match(s, /_embeddedHost.windowScene == scene\) \[self dismiss\]/);
  const c = source('Reborn/RBController.m');
  assert.match(c, /\[_pencilGesture.view removeGestureRecognizer:_pencilGesture\]/);
  assert.match(c, /_pencilGesture = nil/);
});
test('drawing engine shares native rendering without synthesizing UIKit events', () => {
  const s = source('Engine/ACEDrawingView.m');
  for (const [phase, method] of [['Began','Begin'], ['Moved','Move'], ['Ended','End']]) {
    assert.match(s, new RegExp('touches'+phase+'[\\s\\S]*?rb'+method+'StrokeWithTouch:\\[touches anyObject\\]'));
  }
  assert.match(s, /rbCancelStroke[\s\S]*?ACEDrawingDraggableTextTool[\s\S]*?self.currentTool = nil/);
  assert.match(s, /if \(!touch \|\| !self.currentTool\) return/);
});
test('experimental workflow cannot write release, repository or production software source', () => {
  const s = source('.github/workflows/build.yml');
  assert.match(s, /branches: \[experimental\/touch-separation\]/);
  assert.match(s, /contents: read/);
  assert.match(s, /github.ref == 'refs\/heads\/experimental\/touch-separation'/);
  assert.match(s, /0\.2\.\$\{GITHUB_RUN_NUMBER\}~experimental/);
  assert.match(s, /name: Dr4wReborn-touch-separation-deb/);
  assert.doesNotMatch(s, /gh release create|git push|contents: write/);
});

test('fallback is visible and a local retry does not depend on cross-process settings', () => {
  const m = source('Reborn/RBManager.m');
  const c = source('Reborn/RBController.m');
  assert.match(m, /\[\[RBFloating shared\] hide\];\s*if \(\[self presentEmbeddedForScene:scene\]\) return/);
  assert.match(m, /实际模式：传统（分流失败/);
  assert.match(c, /self.separatesPencilTouches \? @"分流" : @"传统"/);
  assert.match(c, /本次尝试笔指分流（清空当前笔迹）/);
  assert.match(m, /retryTouchSeparation[\s\S]*?presentWithTouchSeparation:YES manual:YES/);
  assert.match(m, /_presentationGeneration != generation/);
  assert.match(m, /_embeddedController && !_manualSeparation && !RBSettingBool/);
});
test('finger probe never claims, cancels or delays direct touches', () => {
  const s = source('Reborn/RBPencilGesture.m').split('@implementation RBDirectTouchProbe')[1];
  assert.match(s, /allowedTouchTypes = @\[@\(UITouchTypeDirect\)\]/);
  assert.match(s, /cancelsTouchesInView = NO/);
  assert.match(s, /delaysTouchesBegan = NO/);
  assert.match(s, /delaysTouchesEnded = NO/);
  assert.match(s, /!\[touch.view isDescendantOfView:overlay\]/);
  assert.match(s, /self.state = UIGestureRecognizerStateFailed/);
  assert.doesNotMatch(s, /UIGestureRecognizerStateBegan|rbBeginStroke/);
  const c = source('Reborn/RBController.m');
  assert.match(c, /_directProbe.sawHostFinger/);
  assert.match(c, /\[_directProbe.view removeGestureRecognizer:_directProbe\]/);
});

test('Intel hosted runner preserves both iPhoneOS target slices', () => {
  const s = source('.github/workflows/build.yml');
  assert.match(s, /runs-on: macos-15-intel/);
  for (const arch of ['arm64', 'arm64e'])
    assert.equal((s.match(new RegExp('-target '+arch+'-apple-ios15.0','g')) || []).length, 2);
  for (const binary of ['Dr4wReborn.dylib', 'Dr4wRebornPrefs'])
    assert.ok(s.includes('lipo -verify_arch arm64 arm64e '+binary));
});
