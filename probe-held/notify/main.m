#import <AppKit/AppKit.h>
#import <UserNotifications/UserNotifications.h>
static void say(NSString *format, ...) { va_list a; va_start(a, format); NSString *s = [[NSString alloc] initWithFormat:format arguments:a]; va_end(a); fprintf(stderr, "row: %s\n", s.UTF8String); }
static UNMutableNotificationContent *made(NSString *text, NSString *where) {
  UNMutableNotificationContent *c = [UNMutableNotificationContent new];
  c.title = [where isEqual:@"title"] ? text : @"T"; c.subtitle = [where isEqual:@"subtitle"] ? text : @"S"; c.body = [where isEqual:@"body"] ? text : @"B"; return c;
}
static NSString *of(UNNotificationContent *c, NSString *where) { return [c valueForKey:where]; }
int main(void) { @autoreleasepool {
  [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
  NSArray *texts = @[@"50% done", @"50%% done", @"100% %@ %s %% done", @"100%% %%@ %%s %%%% done", @"a %d b %1$@ c %", @"5% off"];
  say(@"macOS %@", NSProcessInfo.processInfo.operatingSystemVersionString);
  for (NSString *w in @[@"title", @"subtitle", @"body"]) for (NSString *t in texts) {
    UNMutableNotificationContent *c = made(t, w); NSString *set = of(c, w), *copied = of([c copy], w), *packed = @"(no)";
    @try { NSData *d = [NSKeyedArchiver archivedDataWithRootObject:[c copy] requiringSecureCoding:YES error:nil]; packed = of([NSKeyedUnarchiver unarchivedObjectOfClass:UNNotificationContent.class fromData:d error:nil], w); } @catch (NSException *e) { packed = e.name; }
    say(@"set %@ [%@] -> read [%@] copied [%@] archived [%@]", w, t, set, copied, packed);
  }
  UNUserNotificationCenter *center = UNUserNotificationCenter.currentNotificationCenter;
  [center getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *s) { say(@"authorization before: %ld", (long)s.authorizationStatus); }];
  [center requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionProvisional completionHandler:^(BOOL granted, NSError *e) {
    say(@"provisional granted %d error %@", granted, e.localizedDescription);
    [texts enumerateObjectsUsingBlock:^(NSString *t, NSUInteger i, BOOL *stop) {
      UNMutableNotificationContent *c = made(t, @"body"); c.title = [NSString stringWithFormat:@"T%lu %@", i, t]; c.subtitle = t; c.threadIdentifier = [NSString stringWithFormat:@"t%lu", i];
      [center addNotificationRequest:[UNNotificationRequest requestWithIdentifier:[NSString stringWithFormat:@"n%lu", i] content:c trigger:nil] withCompletionHandler:^(NSError *e2) { if (e2) say(@"add %lu: %@", i, e2.localizedDescription); }];
    }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
      [center getDeliveredNotificationsWithCompletionHandler:^(NSArray<UNNotification *> *list) {
        say(@"delivered %lu", list.count);
        for (UNNotification *n in list) say(@"delivered %@ title [%@] subtitle [%@] body [%@]", n.request.identifier, n.request.content.title, n.request.content.subtitle, n.request.content.body);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 75 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ exit(0); });
      }];
    });
  }];
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 120 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ say(@"timed out"); exit(1); });
  [NSApp run];
} }
