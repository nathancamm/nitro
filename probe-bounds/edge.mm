#import <AppKit/AppKit.h>
static void Say(const char *what, NSWindow *w) { NSRect f = w.frame, s = NSScreen.screens.firstObject.frame; printf("row: %s: %gx%g at %g,%g\n", what, f.size.width, f.size.height, f.origin.x, NSMaxY(s) - NSMaxY(f)); }
static void Try(const char *name, NSRect top, NSWindowStyleMask extra, bool tiling) {
  @autoreleasepool {
    CGFloat h = NSMaxY(NSScreen.screens.firstObject.frame);
    NSRect r = NSMakeRect(top.origin.x, h - top.origin.y - top.size.height, top.size.width, top.size.height);
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 600, 400) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable | extra backing:NSBackingStoreBuffered defer:NO];
    w.releasedWhenClosed = NO;
    if (!tiling) w.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary;
    [w setFrame:r display:NO]; printf("row: == %s\n", name); Say("set", w);
    NSRect c = [w constrainFrameRect:r toScreen:NSScreen.screens.firstObject]; printf("row: constrainFrameRect would give %gx%g at %g,%g\n", c.size.width, c.size.height, c.origin.x, h - NSMaxY(c));
    [w orderFront:nil]; Say("shown", w);
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1]]; Say("a second later", w);
    [w setFrame:r display:YES]; Say("set again while shown", w);
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1]]; Say("a second later", w);
    [w orderOut:nil];
  }
}
int main() {
  [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular]; [NSApp finishLaunching];
  NSRect v = NSScreen.mainScreen.visibleFrame; printf("row: visible %gx%g at %g,%g from the bottom\n", v.size.width, v.size.height, v.origin.x, v.origin.y);
  Try("left edge and past the Dock", NSMakeRect(-100, 160, 900, 600), 0, true);
  Try("left edge only", NSMakeRect(-100, 100, 900, 500), 0, true);
  Try("left edge only, full-size content", NSMakeRect(-100, 100, 900, 500), NSWindowStyleMaskFullSizeContentView, false);
  Try("past the Dock only", NSMakeRect(50, 160, 900, 600), NSWindowStyleMaskFullSizeContentView, false);
  return 0;
}
