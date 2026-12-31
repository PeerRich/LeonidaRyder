// Checks that the sign-in shim notices the address a sign-in ends at, through a redirect made by the page.
// With an address as argument it opens that instead and waits.
#import <AppKit/AppKit.h>

void lr_signin_open(const uint8_t *url, size_t url_n, const uint8_t *back, size_t back_n);
void lr_signin_close(void);
void lr_https(const uint8_t *url, size_t url_n, const uint8_t *authorization, size_t auth_n, const uint8_t *form, size_t form_n);
size_t lr_signin_next(uint8_t *out, size_t max);

static NSString *wait_for_event(double seconds) {
    static uint8_t buffer[16384];
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (end.timeIntervalSinceNow > 0) {
        NSEvent *e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate dateWithTimeIntervalSinceNow:0.01] inMode:NSDefaultRunLoopMode dequeue:YES];
        if (e) [NSApp sendEvent:e];
        size_t n = lr_signin_next(buffer, sizeof buffer);
        if (n) return [[NSString alloc] initWithBytes:buffer length:n encoding:NSUTF8StringEncoding];
    }
    return @"nothing";
}

static void open_page(NSString *url, NSString *back) {
    NSData *u = [url dataUsingEncoding:NSUTF8StringEncoding], *b = [back dataUsingEncoding:NSUTF8StringEncoding];
    lr_signin_open(u.bytes, u.length, b.bytes, b.length);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [NSApp finishLaunching];
        NSString *back = @"https://remoteplay.dl.playstation.net/remoteplay/redirect";
        if (argc > 1) {
            open_page(@(argv[1]), back);
            printf("%s\n", wait_for_event(20).UTF8String);
            return 0;
        }
        NSString *want = [back stringByAppendingString:@"?code=v3.Test-1&cid=2"];
        NSString *html = [NSString stringWithFormat:@"data:text/html,<script>setTimeout(()=>{location.href='%@'},200)</script>", want];
        open_page([html stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLFragmentAllowedCharacterSet], back);
        NSString *got = wait_for_event(15);
        bool caught = [got isEqualToString:[@"redirect\t" stringByAppendingString:want]];
        printf("Sign-in address caught: %s\n", caught ? "yes" : got.UTF8String);
        lr_https((const uint8_t *)"http://example.com", 18, NULL, 0, NULL, 0);
        bool plain = [wait_for_event(5) hasPrefix:@"offline"];
        printf("Unencrypted request refused: %s\n", plain ? "yes" : "no");
        printf(caught && plain ? "ok\n" : "FAILED\n");
        return caught && plain ? 0 : 1;
    }
}
