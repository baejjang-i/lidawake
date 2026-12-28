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
#if defined(MENU)
        NSMenu *m = [NSMenu new];
#if MENU == 2
        for (NSString *t in @[@"● 작동 중", @"절전모드 방지: 적용 중", @"화면 잠금 방지: 적용 중", @"아이콘을 클릭하면 켜고 끌 기능",
                              @"절전모드 방지 (덮개를 닫아도 유지)", @"화면 잠금 방지 (덮개를 연 동안)"])
            [m addItemWithTitle:t action:nil keyEquivalent:@""];
#endif
        [m addItemWithTitle:@"Quit" action:@selector(terminate:) keyEquivalent:@"q"];
        item.menu = m;
#endif
        [app run];
    }
    return 0;
}
