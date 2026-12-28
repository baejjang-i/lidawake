// 하한선 측정용: 메뉴 막대 아이콘만 있는 최소 앱 (Objective-C)
#import <Cocoa/Cocoa.h>
static NSStatusItem *item;
int main(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        item = [[NSStatusBar systemStatusBar] statusItemWithLength:NSSquareStatusItemLength];
#if defined(IMG)
        NSImage *i = [NSImage imageNamed:@"LidOpenTemplate"];
        i.template = YES;
        item.button.image = i;
#elif defined(VEC)
        NSImage *i = [NSImage imageWithSize:NSMakeSize(22, 16) flipped:NO drawingHandler:^BOOL(NSRect r) {
            [[NSColor blackColor] setFill];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(1, 3, 20, 4) xRadius:2 yRadius:2] fill];
            return YES;
        }];
        i.template = YES;
        item.button.image = i;
#else
        item.button.title = @"L";
#endif
        [app run];
    }
    return 0;
}
