// MeetHub CEF bridge: native child view and main-thread lifecycle.
#import <Cocoa/Cocoa.h>
#include <crt_externs.h>
#include <string>
#include "include/cef_app.h"
#include "include/cef_application_mac.h"
#include "include/cef_client.h"
#include "include/cef_permission_handler.h"
#include "include/wrapper/cef_library_loader.h"
#if !defined(CEF_USE_SANDBOX)
#error CEF helpers must be built with sandbox support
#endif
#define EXPORT extern "C" __attribute__((visibility("default")))
namespace {
CefScopedLibraryLoader* loader = nullptr;
CefRefPtr<CefBrowser> browser;
CefRefPtr<CefMediaAccessCallback> media;
NSView* parentView = nil;
NSTimer* pump = nil;
bool prepared = false, initialized = false, attempted = false, contextReady = false;
bool pumping = false, terminating = false;
int status = 0;
int shutdownEngine() {
    if (browser || media || pumping) return 0;
    [pump invalidate]; pump = nil;
    if (initialized) {
        initialized = false; contextReady = false;
        CefShutdown();
    }
    return 1;
}
void closeBrowser() {
    if (media) { media->Cancel(); media = nullptr; }
    if (browser && status != 4) {
        status = 4;
        browser->GetHost()->CloseBrowser(true);
    } else if (!browser) { status = 0; }
}
}
@interface MeetHubApplication : NSApplication<CefAppProtocol>
@property(nonatomic, assign) BOOL cefDispatchingEvent;
- (void)finishTermination:(id)sender;
@end
@implementation MeetHubApplication
- (BOOL)isHandlingSendEvent { return self.cefDispatchingEvent; }
- (void)setHandlingSendEvent:(BOOL)value { self.cefDispatchingEvent = value; }
- (void)sendEvent:(NSEvent*)event {
    BOOL previous = self.cefDispatchingEvent;
    self.cefDispatchingEvent = YES;
    @try { [super sendEvent:event]; }
    @finally { self.cefDispatchingEvent = previous; }
}
- (void)terminate:(id)sender {
    if (!initialized) { [super terminate:sender]; return; }
    if (terminating) return;
    terminating = true;
    closeBrowser();
    [NSTimer scheduledTimerWithTimeInterval:0.05 repeats:YES block:^(NSTimer* timer) {
        if (shutdownEngine()) {
            [timer invalidate];
            [self finishTermination:sender];
        }
    }];
}
- (void)finishTermination:(id)sender { [super terminate:sender]; }
@end
namespace {
class ApplicationHooks final : public CefApp, public CefBrowserProcessHandler {
 public:
    CefRefPtr<CefBrowserProcessHandler> GetBrowserProcessHandler() override { return this; }
    void OnContextInitialized() override { contextReady = true; }
 private:
    IMPLEMENT_REFCOUNTING(ApplicationHooks);
};
class ChildClient final : public CefClient, public CefLifeSpanHandler, public CefLoadHandler, public CefPermissionHandler {
 public:
    CefRefPtr<CefLifeSpanHandler> GetLifeSpanHandler() override { return this; }
    CefRefPtr<CefLoadHandler> GetLoadHandler() override { return this; }
    CefRefPtr<CefPermissionHandler> GetPermissionHandler() override { return this; }
    void OnAfterCreated(CefRefPtr<CefBrowser> value) override {
        browser = value; status = 2;
        NSView* child = (__bridge NSView*)value->GetHost()->GetWindowHandle();
        if (child && parentView) {
            child.frame = parentView.bounds;
            child.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        }
    }
    bool DoClose(CefRefPtr<CefBrowser> value) override {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (parentView) {
                for (NSView* subview in [parentView.subviews copy]) [subview removeFromSuperview];
            }
        });
        return true;
    }
    void OnBeforeClose(CefRefPtr<CefBrowser> value) override {
        if (media) { media->Cancel(); media = nullptr; }
        browser = nullptr; parentView = nil; status = 0;
    }
    bool OnBeforePopup(CefRefPtr<CefBrowser> b, CefRefPtr<CefFrame> frame, int popup_id,
                       const CefString& url, const CefString& target_frame,
                       WindowOpenDisposition disposition, bool gesture,
                       const CefPopupFeatures& features, CefWindowInfo& info,
                       CefRefPtr<CefClient>& client, CefBrowserSettings& settings,
                       CefRefPtr<CefDictionaryValue>& extra, bool* no_js) override {
        return true; // No untracked popup windows.
    }
    void OnLoadEnd(CefRefPtr<CefBrowser> b, CefRefPtr<CefFrame> frame, int httpStatus) override {
        if (frame->IsMain() && status != 4) status = 3;
    }
    void OnLoadError(CefRefPtr<CefBrowser> b, CefRefPtr<CefFrame> frame, ErrorCode error,
                     const CefString& text, const CefString& url) override {
        if (frame->IsMain() && error != ERR_ABORTED && status != 4) status = -2;
    }
    bool OnRequestMediaAccessPermission(CefRefPtr<CefBrowser> b, CefRefPtr<CefFrame> frame,
                                        const CefString& requestingOrigin, uint32_t requested,
                                        CefRefPtr<CefMediaAccessCallback> callback) override {
        const uint32_t devices = CEF_MEDIA_PERMISSION_DEVICE_AUDIO_CAPTURE | CEF_MEDIA_PERMISSION_DEVICE_VIDEO_CAPTURE;
        NSString* origin = [NSString stringWithUTF8String:requestingOrigin.ToString().c_str()];
        NSURL* parsed = [NSURL URLWithString:origin ?: @""];
        if (!requested || (requested & ~devices) || media || ![parsed.scheme isEqualToString:@"https"] ||
            !parentView.window || parentView.hidden || !parentView.window.isVisible || status == 4) {
            callback->Cancel(); return true;
        }
        media = callback;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!media || !parentView.window || status == 4) {
                if (media) { media->Cancel(); media = nullptr; }
                return;
            }
            NSAlert* alert = [[NSAlert alloc] init];
            alert.messageText = @"Allow meeting camera or microphone access?";
            alert.informativeText = [NSString stringWithFormat:@"%@ is requesting media access. Only allow sites you trust.", origin];
            [alert addButtonWithTitle:@"Allow"];
            [alert addButtonWithTitle:@"Deny"];
            [alert beginSheetModalForWindow:parentView.window completionHandler:^(NSModalResponse response) {
                if (!media) return;
                auto pending = media; media = nullptr;
                if (response == NSAlertFirstButtonReturn && browser && status != 4) pending->Continue(requested);
                else pending->Cancel();
            }];
        });
        return true;
    }
 private:
    IMPLEMENT_REFCOUNTING(ChildClient);
};
}
EXPORT int mh_cef_prepare() {
    if (![NSThread isMainThread]) return 0;
    if (prepared) return 1;
    [MeetHubApplication sharedApplication];
    prepared = [NSApp isKindOfClass:[MeetHubApplication class]];
    return prepared ? 1 : 0;
}
EXPORT int mh_cef_start(const char* profile) {
    if (!prepared || !profile || terminating || ![NSThread isMainThread]) return 0;
    if (initialized) return 1;
    if (attempted) return 0;
    attempted = true;
    loader = new CefScopedLibraryLoader;
    if (!loader->LoadInMain()) { status = -1; return 0; }
    CefSettings settings;
    settings.no_sandbox = false;
    settings.command_line_args_disabled = true;
    CefString(&settings.root_cache_path) = profile;
    CefString(&settings.cache_path) = profile;
    settings.persist_session_cookies = true;
    settings.log_severity = LOGSEVERITY_ERROR;
    NSString* root = NSBundle.mainBundle.bundlePath;
    CefString(&settings.main_bundle_path) = root.UTF8String;
    CefString(&settings.framework_dir_path) = [[root stringByAppendingPathComponent:@"Contents/Frameworks/Chromium Embedded Framework.framework"] UTF8String];
    CefString(&settings.browser_subprocess_path) = [[root stringByAppendingPathComponent:@"Contents/Frameworks/MeetHub Helper.app/Contents/MacOS/MeetHub Helper"] UTF8String];
    CefString(&settings.log_file) = (std::string(profile) + "/chromium-startup.log");
    CefMainArgs args(*_NSGetArgc(), *_NSGetArgv());
    if (!CefInitialize(args, settings, new ApplicationHooks, nullptr)) { status = -1; return 0; }
    initialized = true;
    pump = [NSTimer timerWithTimeInterval:0.016 repeats:YES block:^(NSTimer* timer) {
        if (initialized && !pumping) {
            pumping = true; CefDoMessageLoopWork(); pumping = false;
        }
    }];
    [[NSRunLoop mainRunLoop] addTimer:pump forMode:NSRunLoopCommonModes];
    return 1;
}
EXPORT int mh_cef_ready() { return contextReady ? 1 : (attempted && !initialized ? -1 : 0); }
EXPORT int mh_cef_state() { return status; }
EXPORT int mh_cef_open(void* surface, const char* url) {
    if (!surface || !url || !initialized || !contextReady || browser || terminating || ![NSThread isMainThread]) return 0;
    NSView* view = (__bridge NSView*)surface;
    if (!view.window || view.bounds.size.width <= 0 || view.bounds.size.height <= 0) return 0;
    parentView = view; status = 1;
    CefWindowInfo windowInfo;
    windowInfo.SetAsChild((__bridge void*)view, CefRect(0, 0, (int)view.bounds.size.width, (int)view.bounds.size.height));
    windowInfo.runtime_style = CEF_RUNTIME_STYLE_ALLOY;
    CefBrowserSettings settings;
    auto result = CefBrowserHost::CreateBrowserSync(windowInfo, new ChildClient, url, settings, nullptr, nullptr);
    if (!result) { status = -1; parentView = nil; return 0; }
    return 1;
}
EXPORT int mh_cef_close() { closeBrowser(); return 1; }
EXPORT int mh_cef_shutdown() { return shutdownEngine(); }
