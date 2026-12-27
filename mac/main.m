// streamtype for Mac: one window showing index.html from inside the app.
// No server and no network. Entries are written as Markdown files to a folder.
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#import <LocalAuthentication/LocalAuthentication.h>
#import <Security/Security.h>

static NSString *const kFolder = @"folder";
static NSString *const kOnTop  = @"keepOnTop";

@interface App : NSObject <NSApplicationDelegate, WKURLSchemeHandler, WKScriptMessageHandlerWithReply,
                           WKUIDelegate, WKNavigationDelegate>
@property (strong) NSWindow *window;
@property (strong) WKWebView *web;
@property BOOL quitting;
@end

@implementation App

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    [self buildMenu];

    WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
    // A scheme of our own gives the page a stable origin, so its storage persists
    [config setURLSchemeHandler:self forURLScheme:@"streamtype"];
    [config.userContentController addScriptMessageHandlerWithReply:self
                                                      contentWorld:WKContentWorld.pageWorld
                                                              name:@"native"];

    NSRect frame = NSMakeRect(0, 0, 900, 600);
    self.web = [[WKWebView alloc] initWithFrame:frame configuration:config];
    self.web.UIDelegate = self;
    self.web.navigationDelegate = self;

    self.window = [[NSWindow alloc] initWithContentRect:frame
                                              styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                        NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
                                                backing:NSBackingStoreBuffered
                                                  defer:NO];
    self.window.releasedWhenClosed = NO;
    self.window.title = @"streamtype";
    self.window.titleVisibility = NSWindowTitleHidden;
    self.window.titlebarAppearsTransparent = YES;
    self.window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.window.backgroundColor = [NSColor colorWithSRGBRed:15 / 255.0 green:15 / 255.0 blue:15 / 255.0 alpha:1];
    self.window.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary;
    self.window.minSize = NSMakeSize(360, 320);
    self.window.contentView = self.web;
    [self.window center];
    [self.window setFrameAutosaveName:@"main"];
    [self applyOnTop];

    [self.web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:@"streamtype://app/"]]];
    [self.window makeKeyAndOrderFront:nil];
    [self.window makeFirstResponder:self.web];
    [NSApp activateIgnoringOtherApps:YES];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app { return YES; }

// Write the last words before quitting, but never hang on it
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)app {
    if (self.quitting) return NSTerminateLater;
    self.quitting = YES;
    __block BOOL replied = NO;
    void (^finish)(void) = ^{
        if (replied) return;
        replied = YES;
        [NSApp replyToApplicationShouldTerminate:YES];
    };
    [self.web callAsyncJavaScript:@"await flushForQuit()"
                        arguments:nil
                          inFrame:nil
                   inContentWorld:WKContentWorld.pageWorld
                completionHandler:^(id result, NSError *error) { finish(); }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), finish);
    return NSTerminateLater;
}

#pragma mark Page

- (void)webView:(WKWebView *)web startURLSchemeTask:(id<WKURLSchemeTask>)task {
    NSURL *url = task.request.URL;
    NSData *data = nil;
    if (url.path.length == 0 || [url.path isEqualToString:@"/"]) {
        data = [NSData dataWithContentsOfURL:[[NSBundle mainBundle] URLForResource:@"index" withExtension:@"html"]];
    }
    if (!data) { // icons and manifest aren't needed inside the app
        [task didFailWithError:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorFileDoesNotExist userInfo:nil]];
        return;
    }
    [task didReceiveResponse:[[NSURLResponse alloc] initWithURL:url
                                                       MIMEType:@"text/html"
                                          expectedContentLength:(NSInteger)data.length
                                               textEncodingName:@"utf-8"]];
    [task didReceiveData:data];
    [task didFinish];
}

- (void)webView:(WKWebView *)web stopURLSchemeTask:(id<WKURLSchemeTask>)task {}

- (void)webViewWebContentProcessDidTerminate:(WKWebView *)web { [web reload]; }

// confirm() in the page
- (void)webView:(WKWebView *)web runJavaScriptConfirmPanelWithMessage:(NSString *)message
                                                     initiatedByFrame:(WKFrameInfo *)frame
                                                    completionHandler:(void (^)(BOOL))done {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = message;
    [alert addButtonWithTitle:@"OK"];
    [alert addButtonWithTitle:@"Cancel"];
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        done(response == NSAlertFirstButtonReturn);
    }];
}

// <input type="file"> in the page
- (void)webView:(WKWebView *)web runOpenPanelWithParameters:(WKOpenPanelParameters *)parameters
                                           initiatedByFrame:(WKFrameInfo *)frame
                                          completionHandler:(void (^)(NSArray<NSURL *> *))done {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.directoryURL = [self folder];
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        done(response == NSModalResponseOK ? panel.URLs : nil);
    }];
}

#pragma mark Files

- (NSURL *)folder {
    NSString *path = [[NSUserDefaults standardUserDefaults] stringForKey:kFolder];
    if (path) return [NSURL fileURLWithPath:path isDirectory:YES];
    return [NSURL fileURLWithPath:[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/streamtype"]
                      isDirectory:YES];
}

- (void)userContentController:(WKUserContentController *)controller
      didReceiveScriptMessage:(WKScriptMessage *)message
                 replyHandler:(void (^)(id, NSString *))reply {
    NSDictionary *body = [message.body isKindOfClass:[NSDictionary class]] ? message.body : @{};
    NSString *op   = body[@"op"];
    NSString *name = [body[@"name"] lastPathComponent]; // stay inside the folder
    NSString *text = body[@"text"];
    // The page names the folder it means, so a change of folder can't redirect a write under way
    NSString *path = body[@"path"];
    NSURL *folder  = path ? [NSURL fileURLWithPath:path isDirectory:YES] : [self folder];
    NSFileManager *files = [NSFileManager defaultManager];
    NSError *error = nil;

    if ([op isEqualToString:@"folder"]) {
        reply(@{ @"name": folder.lastPathComponent, @"path": folder.path }, nil);

    } else if ([op isEqualToString:@"read"] && name) {
        NSURL *file = [folder URLByAppendingPathComponent:name];
        if (![files fileExistsAtPath:file.path]) { reply([NSNull null], nil); return; }
        NSString *contents = [NSString stringWithContentsOfURL:file encoding:NSUTF8StringEncoding error:&error];
        reply(contents, contents ? nil : error.localizedDescription);

    } else if ([op isEqualToString:@"write"] && name && text) {
        BOOL ok = [files createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:&error]
               && [text writeToURL:[folder URLByAppendingPathComponent:name]
                        atomically:YES
                          encoding:NSUTF8StringEncoding
                             error:&error];
        reply(ok ? @YES : nil, ok ? nil : error.localizedDescription);

    } else if ([op isEqualToString:@"remove"] && name) {
        BOOL ok = [files removeItemAtURL:[folder URLByAppendingPathComponent:name] error:&error];
        reply(ok ? @YES : nil, ok ? nil : error.localizedDescription);

    } else if ([op isEqualToString:@"hasTouch"]) {
        reply(@([[[LAContext alloc] init] canEvaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics error:nil]), nil);

    } else if ([op isEqualToString:@"keepKey"] && body[@"name"] && text) {
        OSStatus status = [self keepKey:text account:body[@"name"]];
        reply(status == errSecSuccess ? @YES : nil, status == errSecSuccess ? nil : @"keychain refused");

    } else if ([op isEqualToString:@"touchKey"] && body[@"name"]) {
        [self touchKeyForAccount:body[@"name"] reply:reply];

    } else if ([op isEqualToString:@"choose"]) {
        NSOpenPanel *panel = [NSOpenPanel openPanel];
        panel.canChooseFiles = NO;
        panel.canChooseDirectories = YES;
        panel.canCreateDirectories = YES;
        panel.prompt = @"Save here";
        panel.message = @"Entries are kept here as Markdown files. An Obsidian vault folder works well.";
        [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
            if (response != NSModalResponseOK) { reply([NSNull null], nil); return; }
            [[NSUserDefaults standardUserDefaults] setObject:panel.URL.path forKey:kFolder];
            reply(@{ @"name": panel.URL.lastPathComponent, @"path": panel.URL.path }, nil);
        }];

    } else if ([op isEqualToString:@"save"] && name && text) {
        NSSavePanel *panel = [NSSavePanel savePanel];
        panel.nameFieldStringValue = name;
        [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
            if (response != NSModalResponseOK) { reply(@NO, nil); return; }
            NSError *saveError = nil;
            BOOL ok = [text writeToURL:panel.URL atomically:YES encoding:NSUTF8StringEncoding error:&saveError];
            reply(ok ? @YES : nil, ok ? nil : saveError.localizedDescription);
        }];

    } else if ([op isEqualToString:@"copy"] && text) {
        NSPasteboard *pasteboard = [NSPasteboard generalPasteboard];
        [pasteboard clearContents];
        reply(@([pasteboard setString:text forType:NSPasteboardTypeString]), nil);

    } else if ([op isEqualToString:@"reveal"]) {
        [files createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
        reply(@([[NSWorkspace sharedWorkspace] openURL:folder]), nil);

    } else {
        reply(nil, @"unknown request");
    }
}

#pragma mark Touch ID

// The key to private entries sits in the login keychain, readable by this app.
// Touch ID is checked here before it is handed to the page.
- (NSMutableDictionary *)keychainItem:(NSString *)account {
    return [@{ (__bridge id)kSecClass:       (__bridge id)kSecClassGenericPassword,
               (__bridge id)kSecAttrService: @"com.lvdagilis.streamtype",
               (__bridge id)kSecAttrAccount: account } mutableCopy];
}

- (OSStatus)keepKey:(NSString *)key account:(NSString *)account {
    NSMutableDictionary *item = [self keychainItem:account];
    SecItemDelete((__bridge CFDictionaryRef)item);
    item[(__bridge id)kSecValueData] = [key dataUsingEncoding:NSUTF8StringEncoding];
    return SecItemAdd((__bridge CFDictionaryRef)item, NULL);
}

- (void)touchKeyForAccount:(NSString *)account reply:(void (^)(id, NSString *))reply {
    LAContext *context = [[LAContext alloc] init];
    context.localizedFallbackTitle = @"Use password";
    // The reply block runs on a private queue. Reading there is fine, as the
    // keychain may show its own prompt; answering the page must be on main.
    [context evaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics
            localizedReason:@"open your private entries"
                      reply:^(BOOL success, NSError *error) {
        NSString *key = nil;
        if (success) {
            NSMutableDictionary *query = [self keychainItem:account];
            query[(__bridge id)kSecReturnData] = @YES;
            CFTypeRef found = NULL;
            if (SecItemCopyMatching((__bridge CFDictionaryRef)query, &found) == errSecSuccess) {
                key = [[NSString alloc] initWithData:(__bridge_transfer NSData *)found encoding:NSUTF8StringEncoding];
            }
        }
        NSString *problem = key ? nil : success ? @"key missing" : @"not unlocked";
        dispatch_async(dispatch_get_main_queue(), ^{ reply(key, problem); });
        [context invalidate]; // also keeps the context alive until here
    }];
}

#pragma mark Menu

- (void)applyOnTop {
    BOOL on = [[NSUserDefaults standardUserDefaults] boolForKey:kOnTop];
    self.window.level = on ? NSFloatingWindowLevel : NSNormalWindowLevel;
}

- (void)toggleOnTop:(NSMenuItem *)item {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:![defaults boolForKey:kOnTop] forKey:kOnTop];
    [self applyOnTop];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (item.action == @selector(toggleOnTop:)) {
        BOOL on = [[NSUserDefaults standardUserDefaults] boolForKey:kOnTop];
        item.state = on ? NSControlStateValueOn : NSControlStateValueOff;
    }
    return YES;
}

- (void)biggerText:(id)sender  { [self.web evaluateJavaScript:@"changeSize(1)" completionHandler:nil]; }
- (void)smallerText:(id)sender { [self.web evaluateJavaScript:@"changeSize(-1)" completionHandler:nil]; }

- (NSMenu *)addMenu:(NSString *)title to:(NSMenu *)bar {
    NSMenuItem *item = [[NSMenuItem alloc] init];
    NSMenu *menu = [[NSMenu alloc] initWithTitle:title];
    item.submenu = menu;
    [bar addItem:item];
    return menu;
}

- (void)buildMenu {
    NSMenu *bar = [[NSMenu alloc] init];

    NSMenu *app = [self addMenu:@"streamtype" to:bar];
    [app addItemWithTitle:@"About streamtype" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""];
    [app addItem:[NSMenuItem separatorItem]];
    [app addItemWithTitle:@"Hide streamtype" action:@selector(hide:) keyEquivalent:@"h"];
    [app addItemWithTitle:@"Quit streamtype" action:@selector(terminate:) keyEquivalent:@"q"];

    NSMenu *edit = [self addMenu:@"Edit" to:bar];
    [edit addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
    [edit addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [edit addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
    [edit addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];

    // Cmd + and Cmd - are handled by the page itself, so no key equivalents here
    NSMenu *view = [self addMenu:@"View" to:bar];
    [view addItemWithTitle:@"Bigger Text" action:@selector(biggerText:) keyEquivalent:@""].target = self;
    [view addItemWithTitle:@"Smaller Text" action:@selector(smallerText:) keyEquivalent:@""].target = self;
    [view addItem:[NSMenuItem separatorItem]];
    [view addItemWithTitle:@"Keep on Top" action:@selector(toggleOnTop:) keyEquivalent:@""].target = self;
    NSMenuItem *full = [view addItemWithTitle:@"Enter Full Screen" action:@selector(toggleFullScreen:) keyEquivalent:@"f"];
    full.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagControl;

    NSMenu *window = [self addMenu:@"Window" to:bar];
    [window addItemWithTitle:@"Minimize" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    [window addItemWithTitle:@"Close" action:@selector(performClose:) keyEquivalent:@"w"];

    NSApp.mainMenu = bar;
}

@end

static App *delegate; // NSApplication doesn't retain its delegate

int main(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        delegate = [[App alloc] init];
        app.delegate = delegate;
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        [app run];
    }
    return 0;
}
