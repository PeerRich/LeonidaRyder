// WebKit and URLSession: Sony's sign-in page, and the two HTTPS requests that follow it. Blood has no
// web view, and its own TLS is not meant for real accounts yet. What the answers mean is decided in Blood.
#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>

@interface SignIn : NSObject <WKNavigationDelegate, WKUIDelegate, NSWindowDelegate>
@end

// Everything here runs on the main thread, which is also the one that polls.
static SignIn *keeper;
static NSWindow *window;
static WKWebView *page;
static NSString *redirect;
static NSMutableArray<NSString *> *events;
static uint32_t asked;

static void say(NSString *kind, NSString *text) {
    if (!events) events = [NSMutableArray new];
    [events addObject:[NSString stringWithFormat:@"%@\t%@", kind, text ?: @""]];
}

static NSString *text_of(const uint8_t *p, size_t n) {
    return [[NSString alloc] initWithBytes:p length:n encoding:NSUTF8StringEncoding] ?: @"";
}

void lr_signin_close(void) {
    NSWindow *w = window;
    window = nil;
    page.navigationDelegate = nil;
    page = nil;
    w.delegate = nil;
    [w close];
}

@implementation SignIn
- (void)webView:(WKWebView *)v decidePolicyForNavigationAction:(WKNavigationAction *)a decisionHandler:(void (^)(WKNavigationActionPolicy))decide {
    NSString *url = a.request.URL.absoluteString;
    if (v == page && a.targetFrame.isMainFrame && [url hasPrefix:redirect]) {
        decide(WKNavigationActionPolicyCancel);
        say(@"redirect", url);
        dispatch_async(dispatch_get_main_queue(), ^{ lr_signin_close(); });
        return;
    }
    decide(WKNavigationActionPolicyAllow);
}
// Links that want a new window open in this one.
- (WKWebView *)webView:(WKWebView *)v createWebViewWithConfiguration:(WKWebViewConfiguration *)c forNavigationAction:(WKNavigationAction *)a windowFeatures:(WKWindowFeatures *)f {
    [v loadRequest:a.request];
    return nil;
}
- (void)webView:(WKWebView *)v didFailProvisionalNavigation:(WKNavigation *)n withError:(NSError *)e {
    // Cancelled, or replaced by the next page.
    if (e.code == NSURLErrorCancelled || [e.domain isEqualToString:WKErrorDomain] || [e.domain isEqualToString:@"WebKitErrorDomain"]) return;
    say(@"failed", e.localizedDescription);
}
- (void)windowWillClose:(NSNotification *)n {
    if (!window) return;
    window = nil;
    page = nil;
    say(@"closed", nil);
}
@end

// Shows `url` in its own window until it leads to an address starting with `back`.
void lr_signin_open(const uint8_t *url, size_t url_n, const uint8_t *back, size_t back_n) {
    NSURL *start = [NSURL URLWithString:text_of(url, url_n)];
    if (!start) { say(@"failed", @"bad address"); return; }
    lr_signin_close();
    redirect = text_of(back, back_n);
    if (!keeper) keeper = [SignIn new];
    WKWebViewConfiguration *c = [WKWebViewConfiguration new];
    // Nothing about the account stays behind.
    c.websiteDataStore = [WKWebsiteDataStore nonPersistentDataStore];
    c.applicationNameForUserAgent = @"Version/18.0 Safari/605.1.15";
    page = [[WKWebView alloc] initWithFrame:NSMakeRect(0, 0, 520, 720) configuration:c];
    page.navigationDelegate = keeper;
    page.UIDelegate = keeper;
    window = [[NSWindow alloc] initWithContentRect:page.frame styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.title = @"Sign in with PlayStation";
    window.contentView = page;
    window.delegate = keeper;
    [window center];
    [window makeKeyAndOrderFront:nil];
    [page loadRequest:[NSURLRequest requestWithURL:start]];
}

// Opens an address in the usual browser.
void lr_open_url(const uint8_t *url, size_t n) {
    NSURL *u = [NSURL URLWithString:text_of(url, n)];
    if ([u.scheme isEqualToString:@"https"]) [NSWorkspace.sharedWorkspace openURL:u];
}

// Sends one HTTPS request: a POST if there is a form, otherwise a GET. The answer arrives as an event.
void lr_https(const uint8_t *url, size_t url_n, const uint8_t *authorization, size_t auth_n, const uint8_t *form, size_t form_n) {
    uint32_t mine = ++asked;
    NSURL *u = [NSURL URLWithString:text_of(url, url_n)];
    if (![u.scheme isEqualToString:@"https"]) { say(@"offline", @"bad address"); return; }
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:u cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    [r setValue:text_of(authorization, auth_n) forHTTPHeaderField:@"Authorization"];
    if (form_n) {
        r.HTTPMethod = @"POST";
        r.HTTPBody = [NSData dataWithBytes:form length:form_n];
        [r setValue:@"application/x-www-form-urlencoded" forHTTPHeaderField:@"Content-Type"];
    }
    static NSURLSession *session;
    if (!session) session = [NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.ephemeralSessionConfiguration];
    [[session dataTaskWithRequest:r completionHandler:^(NSData *d, NSURLResponse *a, NSError *e) {
        NSInteger code = [a isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)a).statusCode : 0;
        NSString *body = d ? text_of(d.bytes, d.length) : @"";
        dispatch_async(dispatch_get_main_queue(), ^{
            if (mine != asked) return;
            if (e) say(@"offline", e.localizedDescription);
            else say(@"answer", [NSString stringWithFormat:@"%ld\t%@", (long)code, body]);
        });
    }] resume];
}

// Copies the next event into `out`; 0 when there is none. One that does not fit becomes "failed".
size_t lr_signin_next(uint8_t *out, size_t max) {
    if (!events.count) return 0;
    NSData *d = [events[0] dataUsingEncoding:NSUTF8StringEncoding];
    [events removeObjectAtIndex:0];
    if (d.length > max) d = [@"failed\tthe answer is too long" dataUsingEncoding:NSUTF8StringEncoding];
    if (d.length > max) return 0;
    memcpy(out, d.bytes, d.length);
    return d.length;
}
