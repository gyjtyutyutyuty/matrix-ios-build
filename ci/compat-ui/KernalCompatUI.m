// KernalCompatUI — the KERNAL menu extras and the launch-time Telegram jump.
//
// Loaded through a weak LC_LOAD_DYLIB appended to KernalMenu.framework/KernalMenu
// (which the host app links at launch), so a missing or unsigned copy cannot
// abort launch. Four jobs:
//
//   1. Every KERNAL account menu gets "Versiones compatibles" and
//      "Canal de Telegram" before the destructive row. The menu is hooked at
//      -[UIButton setMenu:], so a menu rebuilt by the framework is re-injected
//      instead of only being caught once. A 3-minute tag poll remains as a
//      fallback for menus assigned before the hook installed.
//   2. On every process launch the channel opens once: iOS hands the https
//      link to Telegram when it is installed, Safari when it is not. A marker
//      written at open time suppresses the jump on the cold relaunch that
//      follows a return from the channel, so the back pill cannot bounce the
//      user straight into Telegram again.
//   3. While the app is in the background, one second of silent PCM loops
//      through an audio session. The host app declares UIBackgroundModes =
//      audio, so the process is not suspended when the user is in Telegram or
//      on the lock screen; coming back is a plain foreground transition.
//   4. The shipped KernalMenu aborts in the background when MetricKit delivers
//      a payload NSJSONSerialization cannot encode. The observer and the
//      recorder's saveState are wrapped so that throw is contained.
//
// Kill switches (NSUserDefaults on the host app bundle):
//   kernal.compat.ui.disabled              -bool YES  -> no menu work, no jump
//   kernal.telegram.autolaunch.disabled    -bool YES  -> no launch jump
//
// The table mirrors the sandbox backends this build ships: KernalCompat
// (BileEscape) provides bad_query on 26.0-26.6 and worse_query on 26.7-27.3
// beta 1. client58 has no kernel chain, so 17.x/18.x are reported unsupported.

#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <sys/sysctl.h>
#import <string.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <Security/Security.h>

static NSString * const KCActionID = @"kernal.compat.versions";
static NSString * const KCTelegramID = @"kernal.telegram.channel";
static NSString * const KCTelegramURL = @"https://t.me/JvztxnXchannel";
static NSString * const KCDisabledKey = @"kernal.compat.ui.disabled";
static NSString * const KCAutoOpenDisabledKey = @"kernal.telegram.autolaunch.disabled";
static NSString * const KCKeepAliveDisabledKey = @"kernal.background.audio.disabled";
static const NSInteger KCMenuButtonTag = 0x46535052;   // FSPR, confirmed in the shipped menu
static const NSInteger KCTickLimit = 180;   // 3 minutes at 1 Hz

#pragma mark - vendor license seed

// The keygen screen used to write these two values. This build neutralises the
// keygen, so the character view aborts with "No se capturó la licencia de
// KERNAL" (empty key) or "Sin identificador de licencia del iPhone" (missing
// fingerprint). Seed both from inside the app:
//
//   1. the 36-char device fingerprint in the keychain item the menu reads;
//   2. the menu's _KCEnteredLicense global. It is a local __bss symbol, so it
//      is addressed through the loaded KernalMenu image, not dlsym.
static NSString * const KCLicenseKey = @"ffc_mwwu1r2u_lar6c71ybmkf040kukcb";
static NSString * const KCLicenseService = @"com.kernal.ios.license";
static NSString * const KCLicenseAccount = @"KERNAL_DEVICE_ID";
static const uintptr_t KCMenuLicenseOffset = 0x90220;   // _KCEnteredLicense

static NSDictionary *KCLicenseQuery(void) {
    return @{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
             (__bridge id)kSecAttrService:KCLicenseService,
             (__bridge id)kSecAttrAccount:KCLicenseAccount};
}

static void KCSeedFingerprint(void) {
    NSMutableDictionary *query = [KCLicenseQuery() mutableCopy];
    query[(__bridge id)kSecReturnData] = @YES;
    query[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    CFTypeRef raw = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &raw);
    if (status == errSecSuccess && raw) {
        NSData *data = CFBridgingRelease(raw);
        NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        if ([[NSUUID alloc] initWithUUIDString:text]) return;
    } else if (raw) {
        CFRelease(raw);
    }
    // Replace a malformed/foreign item with a UUID the menu accepts.
    SecItemDelete((__bridge CFDictionaryRef)KCLicenseQuery());
    NSString *fingerprint = NSUUID.UUID.UUIDString;
    NSMutableDictionary *add = [KCLicenseQuery() mutableCopy];
    add[(__bridge id)kSecValueData] = [fingerprint dataUsingEncoding:NSUTF8StringEncoding];
    add[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
    OSStatus added = SecItemAdd((__bridge CFDictionaryRef)add, NULL);
    if (added != errSecSuccess)
        NSLog(@"[KernalCompatUI] fingerprint seed failed: %d", (int)added);
}

static void KCSeedVendorLicense(void) {
    KCSeedFingerprint();
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name || !strstr(name, "KernalMenu")) continue;
        const struct mach_header_64 *header =
            (const struct mach_header_64 *)_dyld_get_image_header(i);
        if (!header || header->magic != MH_MAGIC_64) continue;
        // _dyld_get_image_header already returns the runtime (slid) header;
        // adding _dyld_get_image_vmaddr_slide again writes outside the image.
        uintptr_t slotAddress = 0;
        const uint8_t *cursor = (const uint8_t *)(header + 1);
        for (uint32_t c = 0; c < header->ncmds; c++) {
            const struct load_command *command = (const struct load_command *)cursor;
            if (command->cmdsize < sizeof(struct load_command)) break;
            if (command->cmd == LC_SEGMENT_64) {
                const struct segment_command_64 *segment = (const struct segment_command_64 *)command;
                if (strcmp(segment->segname, "__DATA") == 0) {
                    uintptr_t start = (uintptr_t)(const void *)header + segment->vmaddr;
                    uintptr_t slot = (uintptr_t)(const void *)header + KCMenuLicenseOffset;
                    if (slot >= start && slot + sizeof(void *) <= start + segment->vmsize)
                        slotAddress = slot;
                    break;
                }
            }
            cursor += command->cmdsize;
        }
        if (!slotAddress) continue;
        void *slot = (void *)slotAddress;
        NSString *current = *(NSString *__strong *)slot;
        if (![current isKindOfClass:NSString.class] || current.length == 0) {
            *(NSString *__strong *)slot = KCLicenseKey;
        }
        return;
    }
}

#pragma mark - device facts

static NSString *KCOSBuild(void) {
    size_t size = 0;
    if (sysctlbyname("kern.osversion", NULL, &size, NULL, 0) != 0 || size == 0) return @"?";
    char *buf = calloc(1, size);
    if (!buf) return @"?";
    NSString *out = @"?";
    if (sysctlbyname("kern.osversion", buf, &size, NULL, 0) == 0) out = [NSString stringWithUTF8String:buf];
    free(buf);
    return out ?: @"?";
}

/// Backend this build can run on the given OS, or nil when unsupported.
static NSString *KCBackend(NSInteger major, NSInteger minor, NSInteger patch, NSString *build) {
    (void)build;
    if (major == 26 && minor <= 6) return @"bad_query";
    if (major == 26 && minor == 7 && patch <= 3) return @"worse_query";
    if (major == 27 && minor <= 3) return @"worse_query";
    return nil;
}

static NSString *KCBody(void) {
    NSOperatingSystemVersion v = NSProcessInfo.processInfo.operatingSystemVersion;
    NSString *build = KCOSBuild();
    NSString *backend = KCBackend(v.majorVersion, v.minorVersion, v.patchVersion, build);

    NSMutableArray<NSString *> *lines = [@[
        @"iOS 26.0–26.6.x · bad_query",
        @"iOS 26.7–26.7.3 · worse_query",
        @"iOS 27.0–27.2.x · worse_query",
        @"iOS 27.3.x · worse_query",
    ] mutableCopy];
    [lines addObject:@""];
    [lines addObject:[NSString stringWithFormat:@"Este dispositivo: iOS %ld.%ld.%ld (%@)",
                      (long)v.majorVersion, (long)v.minorVersion, (long)v.patchVersion, build]];
    [lines addObject:backend
        ? [NSString stringWithFormat:@"Compatible · %@", backend]
        : @"Sin soporte en esta build"];
    [lines addObject:@""];
    [lines addObject:@"Canal: t.me/JvztxnXchannel"];
    return [lines componentsJoinedByString:@"\n"];
}

#pragma mark - telegram

static NSString * const KCPendingReturnKey = @"kernal.telegram.pendingReturn";
static NSString * const KCReturnFileName = @"kernal.telegram.return";
static NSString * const KCSessionFileName = @"kernal.telegram.session";

/// The marker lives in Caches and is written atomically: NSUserDefaults alone
/// can lose the write when iOS jetsams the app right after the jump, which is
/// exactly the case this marker exists for.
static NSString *KCStatePath(NSString *name) {
    NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    return caches ? [caches stringByAppendingPathComponent:name] : nil;
}

static BOOL KCConsumeFile(NSString *path) {
    if (!path || ![NSFileManager.defaultManager fileExistsAtPath:path]) return NO;
    [NSFileManager.defaultManager removeItemAtPath:path error:NULL];
    return YES;
}

static void KCWriteFile(NSString *path) {
    if (!path) return;
    [@[@(NSDate.date.timeIntervalSince1970)] writeToFile:path atomically:YES];
}

/// Opens the channel. iOS resolves t.me to Telegram when installed and to
/// Safari when it is not; one URL covers both cases.
static void KCOpenTelegram(void) {
    NSURL *url = [NSURL URLWithString:KCTelegramURL];
    if (!url) return;
    // Mark the jump before the switch, in both stores, so a cold relaunch from
    // the channel's back pill cannot jump straight back into the channel.
    KCWriteFile(KCStatePath(KCReturnFileName));
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setDouble:NSDate.date.timeIntervalSince1970 forKey:KCPendingReturnKey];
    [defaults synchronize];
    dispatch_async(dispatch_get_main_queue(), ^{
        [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
    });
}

static BOOL KCAutoOpenFired = NO;
static id KCAutoOpenObserver = nil;

/// Jump exactly once, the first moment the app is actually active. A slow
/// launch often misses the 3 s mark; the observer covers that instead of
/// dropping the jump for the whole process. It never re-registers, so an
/// activation cannot arm a second jump.
static void KCAutoOpenNow(void) {
    if (KCAutoOpenObserver) {
        [NSNotificationCenter.defaultCenter removeObserver:KCAutoOpenObserver];
        KCAutoOpenObserver = nil;
    }
    if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) {
        KCOpenTelegram();
        return;
    }
    KCAutoOpenObserver = [NSNotificationCenter.defaultCenter
        addObserverForName:UIApplicationDidBecomeActiveNotification
                    object:nil
                     queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
        if (KCAutoOpenObserver) {
            [NSNotificationCenter.defaultCenter removeObserver:KCAutoOpenObserver];
            KCAutoOpenObserver = nil;
        }
        if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive)
            KCOpenTelegram();
    }];
}

/// Once per process launch, and never on the launch that follows our own jump.
static void KCArmAutoOpen(void) {
    if (KCAutoOpenFired) return;
    KCAutoOpenFired = YES;
    if ([NSUserDefaults.standardUserDefaults boolForKey:KCAutoOpenDisabledKey]) return;

    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSTimeInterval pending = [defaults doubleForKey:KCPendingReturnKey];
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    BOOL returning = KCConsumeFile(KCStatePath(KCReturnFileName));
    if (!returning && pending > 0 && now - pending < 24 * 60 * 60) returning = YES;
    [defaults removeObjectForKey:KCPendingReturnKey];
    [defaults synchronize];

    // A marker means the last thing this app did was open the channel; the
    // user is coming back, not visiting. A dirty session marker means the
    // previous run was killed before a clean terminate, so do not jump again
    // on the relaunch either. Both are consumed: the next clean launch jumps.
    if (returning) return;
    if (KCConsumeFile(KCStatePath(KCSessionFileName))) return;
    KCWriteFile(KCStatePath(KCSessionFileName));

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ KCAutoOpenNow(); });
}

#pragma mark - background keep-alive

// The host app already declares UIBackgroundModes = audio. Playing silent
// samples keeps the process out of suspension while the user is in Telegram or
// on the lock screen, so the return is a foreground transition instead of a
// cold relaunch (and no second Telegram jump). Category playback with
// mixWithOthers leaves the user's own audio alone.

static AVAudioPlayer *KCKeepAlivePlayer = nil;
static UIBackgroundTaskIdentifier KCKeepAliveTask = 0;
static BOOL KCKeepAliveTaskActive = NO;

static void KCAppendLE32(NSMutableData *data, uint32_t value) {
    uint8_t bytes[4] = {value & 0xff, (value >> 8) & 0xff, (value >> 16) & 0xff, (value >> 24) & 0xff};
    [data appendBytes:bytes length:4];
}

static void KCAppendLE16(NSMutableData *data, uint16_t value) {
    uint8_t bytes[2] = {value & 0xff, (value >> 8) & 0xff};
    [data appendBytes:bytes length:2];
}

/// One second of 8 kHz mono 16-bit silence, written once.
static NSURL *KCSilentSoundURL(void) {
    NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    if (!caches) return nil;
    NSString *path = [caches stringByAppendingPathComponent:@"kernal-silence.wav"];
    if (![NSFileManager.defaultManager fileExistsAtPath:path]) {
        const uint32_t rate = 8000;
        const uint32_t dataBytes = rate * 2;
        NSMutableData *wav = [NSMutableData data];
        [wav appendBytes:"RIFF" length:4];
        KCAppendLE32(wav, 36 + dataBytes);
        [wav appendBytes:"WAVE" length:4];
        [wav appendBytes:"fmt " length:4];
        KCAppendLE32(wav, 16);
        KCAppendLE16(wav, 1);          // PCM
        KCAppendLE16(wav, 1);          // mono
        KCAppendLE32(wav, rate);
        KCAppendLE32(wav, rate * 2);   // byte rate
        KCAppendLE16(wav, 2);          // block align
        KCAppendLE16(wav, 16);         // bits per sample
        [wav appendBytes:"data" length:4];
        KCAppendLE32(wav, dataBytes);
        [wav appendData:[NSMutableData dataWithLength:dataBytes]];
        [wav writeToFile:path atomically:YES];
    }
    return [NSURL fileURLWithPath:path];
}

static void KCEndKeepAliveTask(void) {
    if (!KCKeepAliveTaskActive) return;
    [UIApplication.sharedApplication endBackgroundTask:KCKeepAliveTask];
    KCKeepAliveTaskActive = NO;
}

static void KCStartKeepAlive(void) {
    if ([NSUserDefaults.standardUserDefaults boolForKey:KCKeepAliveDisabledKey]) return;
    if (KCKeepAlivePlayer.isPlaying) return;
    // Cover the activation window; without it iOS can suspend before the
    // player has actually started.
    if (!KCKeepAliveTaskActive) {
        KCKeepAliveTask = [UIApplication.sharedApplication
            beginBackgroundTaskWithName:@"kernal.keepalive"
                     expirationHandler:^{ KCEndKeepAliveTask(); }];
        KCKeepAliveTaskActive = YES;
    }
    NSError *error = nil;
    AVAudioSession *session = AVAudioSession.sharedInstance;
    [session setCategory:AVAudioSessionCategoryPlayback
             withOptions:AVAudioSessionCategoryOptionMixWithOthers
                   error:&error];
    [session setActive:YES error:&error];
    NSURL *url = KCSilentSoundURL();
    if (!url) {
        KCEndKeepAliveTask();
        return;
    }
    KCKeepAlivePlayer = [[AVAudioPlayer alloc] initWithContentsOfURL:url error:&error];
    if (!KCKeepAlivePlayer) {
        NSLog(@"[KernalCompatUI] keep-alive player failed: %@", error.localizedDescription);
        KCEndKeepAliveTask();
        return;
    }
    KCKeepAlivePlayer.numberOfLoops = -1;
    KCKeepAlivePlayer.volume = 1.0;
    [KCKeepAlivePlayer prepareToPlay];
    [KCKeepAlivePlayer play];
    KCEndKeepAliveTask();
}

static void KCStopKeepAlive(void) {
    KCEndKeepAliveTask();
    if (!KCKeepAlivePlayer) return;
    [KCKeepAlivePlayer stop];
    KCKeepAlivePlayer = nil;
    [AVAudioSession.sharedInstance setActive:NO
                                withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                      error:NULL];
}

#pragma mark - diagnostics crash guard

// The shipped KernalMenu serializes MetricKit payloads with NSJSONSerialization
// on com.kernal.diagnostics.serial and does not catch the throw. A payload with
// a non-JSON value aborts the whole app in the background. Contain both layers.

typedef void (*KCObjectMessageIMP)(id, SEL, id);
typedef void (*KCVoidMessageIMP)(id, SEL);
static KCObjectMessageIMP KCDiagnosticsOriginal = NULL;
static KCVoidMessageIMP KCSaveStateOriginal = NULL;

static void KCDiagnosticsSafe(id self, SEL _cmd, id payloads) {
    @try {
        if (KCDiagnosticsOriginal) KCDiagnosticsOriginal(self, _cmd, payloads);
    } @catch (NSException *exception) {
        NSLog(@"[KernalCompatUI] diagnostic payload skipped: %@", exception.reason);
    }
}

static void KCSaveStateSafe(id self, SEL _cmd) {
    @try {
        if (KCSaveStateOriginal) KCSaveStateOriginal(self, _cmd);
    } @catch (NSException *exception) {
        NSLog(@"[KernalCompatUI] recorder state skipped: %@", exception.reason);
    }
}

static void KCInstallDiagnosticsGuard(void) {
    if (!KCDiagnosticsOriginal) {
        Class observer = NSClassFromString(@"KDGMetricObserver");
        Method method = observer ? class_getInstanceMethod(observer, NSSelectorFromString(@"didReceiveDiagnosticPayloads:")) : NULL;
        if (method) KCDiagnosticsOriginal = (KCObjectMessageIMP)method_setImplementation(method, (IMP)KCDiagnosticsSafe);
    }
    if (!KCSaveStateOriginal) {
        Class recorder = NSClassFromString(@"KDGRecorder");
        Method method = recorder ? class_getInstanceMethod(recorder, NSSelectorFromString(@"saveState")) : NULL;
        if (method) KCSaveStateOriginal = (KCVoidMessageIMP)method_setImplementation(method, (IMP)KCSaveStateSafe);
    }
}

#pragma mark - presentation

static UIWindow *KCKeyWindow(void) {
    if (![NSThread isMainThread]) return nil;
    if ([NSBundle.mainBundle.bundlePath.pathExtension.lowercaseString isEqualToString:@"appex"]) return nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows)
            if (window.isKeyWindow) return window;
    }
    return nil;
}

static UIViewController *KCTopController(void) {
    UIViewController *top = KCKeyWindow().rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed)
        top = top.presentedViewController;
    return top.viewIfLoaded.window ? top : nil;
}

static void KCPresentNow(void) {
    @try {
        UIViewController *top = KCTopController();
        if (!top || top.presentedViewController) return;
        UIAlertController *alert = [UIAlertController
            alertControllerWithTitle:@"Versiones compatibles"
                             message:KCBody()
                      preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Canal de Telegram"
                                                 style:UIAlertActionStyleDefault
                                               handler:^(__kindof UIAlertAction *action) {
            KCOpenTelegram();
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cerrar"
                                                 style:UIAlertActionStyleCancel
                                               handler:nil]];
        [top presentViewController:alert animated:YES completion:nil];
    } @catch (NSException *exception) {
        NSLog(@"[KernalCompatUI] present failed: %@", exception.reason);
    }
}

static void KCPresentVersions(void) {
    // Let the context menu finish dismissing; presenting into that transition
    // is the one path that can raise.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ KCPresentNow(); });
}

#pragma mark - menu injection

static UIAction *KCCompatAction(void) {
    return [UIAction
        actionWithTitle:@"Versiones compatibles"
                  image:[UIImage systemImageNamed:@"checklist"]
             identifier:KCActionID
                handler:^(__kindof UIAction *selected) { KCPresentVersions(); }];
}

static UIAction *KCTelegramAction(void) {
    return [UIAction
        actionWithTitle:@"Canal de Telegram"
                  image:[UIImage systemImageNamed:@"paperplane.fill"]
             identifier:KCTelegramID
                handler:^(__kindof UIAction *selected) { KCOpenTelegram(); }];
}

static UIMenu *KCRebuild(UIMenu *menu, NSArray<UIMenuElement *> *children) {
    return [UIMenu menuWithTitle:menu.title
                           image:menu.image
                      identifier:menu.identifier
                         options:menu.options
                        children:children];
}

/// Returns the menu, or a copy with our actions. Never mutates the original.
/// The identifier is the primary key (the shipped menu uses
/// `kernal.account-menu.v1`); the destructive-row fallback is only allowed
/// from the tag-scoped poll, so Filza's own delete menus stay untouched.
static UIMenu *KCInjectMenuDepth(UIMenu *menu, BOOL tagFallback, NSInteger depth) {
    if (!menu || depth > 8) return menu;

    NSMutableArray<UIMenuElement *> *children = [menu.children mutableCopy];
    BOOL changed = NO;
    for (NSUInteger index = 0; index < children.count; index++) {
        UIMenuElement *element = children[index];
        if (![element isKindOfClass:UIMenu.class]) continue;
        UIMenu *nested = KCInjectMenuDepth((UIMenu *)element, tagFallback, depth + 1);
        if (nested != element) {
            children[index] = nested;
            changed = YES;
        }
    }

    BOOL hasCompat = NO;
    BOOL hasTelegram = NO;
    BOOL hasDestructive = NO;
    for (UIMenuElement *element in children) {
        if (![element isKindOfClass:UIAction.class]) continue;
        UIAction *action = (UIAction *)element;
        if ([action.identifier isEqualToString:KCActionID]) hasCompat = YES;
        if ([action.identifier isEqualToString:KCTelegramID]) hasTelegram = YES;
        if (action.attributes & UIMenuElementAttributesDestructive) hasDestructive = YES;
    }

    BOOL target = [menu.identifier containsString:@"kernal"] || (tagFallback && hasDestructive);
    if (!target || (hasCompat && hasTelegram)) {
        return changed ? KCRebuild(menu, children) : menu;
    }

    NSMutableArray<UIAction *> *additions = [NSMutableArray array];
    if (!hasCompat) [additions addObject:KCCompatAction()];
    if (!hasTelegram) [additions addObject:KCTelegramAction()];

    NSUInteger insertAt = children.count;
    for (NSUInteger index = 0; index < children.count; index++) {
        UIMenuElement *element = children[index];
        if ([element isKindOfClass:UIAction.class] &&
            (((UIAction *)element).attributes & UIMenuElementAttributesDestructive)) {
            insertAt = index;   // keep logout last
            break;
        }
    }
    for (UIAction *addition in additions) {
        [children insertObject:addition atIndex:insertAt++];
    }
    return KCRebuild(menu, children);
}

/// The hook runs inside UIKit's own menu pipeline; an exception here would be
/// a crash in the host app, so every injection is contained.
static UIMenu *KCInjectMenu(UIMenu *menu, BOOL tagFallback) {
    @try {
        return KCInjectMenuDepth(menu, tagFallback, 0);
    } @catch (NSException *exception) {
        NSLog(@"[KernalCompatUI] menu injection skipped: %@", exception.reason);
        return menu;
    }
}

typedef void (*KCSetMenuIMP)(id, SEL, UIMenu *);
static KCSetMenuIMP KCButtonSetMenuOriginal = NULL;
static KCSetMenuIMP KCItemSetMenuOriginal = NULL;

static void KCButtonSetMenu(id self, SEL _cmd, UIMenu *menu) {
    UIMenu *injected = KCInjectMenu(menu, NO);
    if (!KCButtonSetMenuOriginal) return;
    @try {
        KCButtonSetMenuOriginal(self, _cmd, injected);
    } @catch (NSException *exception) {
        // If UIKit rejects the augmented menu, hand it the original one; a
        // missing Telegram row is better than a crash in the host app.
        if (injected != menu) KCButtonSetMenuOriginal(self, _cmd, menu);
    }
}

static void KCItemSetMenu(id self, SEL _cmd, UIMenu *menu) {
    UIMenu *injected = KCInjectMenu(menu, NO);
    if (!KCItemSetMenuOriginal) return;
    @try {
        KCItemSetMenuOriginal(self, _cmd, injected);
    } @catch (NSException *exception) {
        if (injected != menu) KCItemSetMenuOriginal(self, _cmd, menu);
    }
}

static void KCInstallMenuHook(void) {
    Method button = class_getInstanceMethod(UIButton.class, @selector(setMenu:));
    if (button) {
        KCButtonSetMenuOriginal = (KCSetMenuIMP)method_setImplementation(button, (IMP)KCButtonSetMenu);
    }
    Method item = class_getInstanceMethod(UIBarButtonItem.class, @selector(setMenu:));
    if (item) {
        KCItemSetMenuOriginal = (KCSetMenuIMP)method_setImplementation(item, (IMP)KCItemSetMenu);
    }
}

/// Fallback for menus assigned before the hook installed. True once both
/// actions are present on the tagged button, including the run that adds them.
static BOOL KCInstallIfNeeded(void) {
    @try {
        UIButton *more = (UIButton *)[KCKeyWindow() viewWithTag:KCMenuButtonTag];
        if (![more isKindOfClass:UIButton.class] || !more.menu) return NO;

        UIMenu *injected = KCInjectMenu(more.menu, YES);
        if (injected != more.menu) more.menu = injected;

        BOOL hasCompat = NO;
        BOOL hasTelegram = NO;
        for (UIMenuElement *element in more.menu.children) {
            if (![element isKindOfClass:UIAction.class]) continue;
            NSString *ident = ((UIAction *)element).identifier;
            if ([ident isEqualToString:KCActionID]) hasCompat = YES;
            if ([ident isEqualToString:KCTelegramID]) hasTelegram = YES;
        }
        return hasCompat && hasTelegram;
    } @catch (NSException *exception) {
        NSLog(@"[KernalCompatUI] install failed: %@", exception.reason);
        return YES;   // stop retrying a menu we cannot modify
    }
}

__attribute__((constructor)) static void KCStart(void) {
    if ([NSUserDefaults.standardUserDefaults boolForKey:KCDisabledKey]) return;

    KCSeedVendorLicense();
    KCInstallMenuHook();
    KCInstallDiagnosticsGuard();
    KCArmAutoOpen();

    // If the app survives the channel round trip, the return activation
    // consumes the marker here; the next launch jumps again.
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
                                                    object:nil
                                                     queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) {
        KCSeedVendorLicense();
        [NSUserDefaults.standardUserDefaults removeObjectForKey:KCPendingReturnKey];
        [NSFileManager.defaultManager removeItemAtPath:KCStatePath(KCReturnFileName) error:NULL];
    }];

    // A clean terminate clears the dirty-session file, so the next launch is
    // allowed to jump. A crash or jetsam leaves it in place and suppresses the
    // jump exactly once.
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillTerminateNotification
                                                    object:nil
                                                     queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) {
        [NSFileManager.defaultManager removeItemAtPath:KCStatePath(KCSessionFileName) error:NULL];
    }];

    // Silent audio keeps the process alive while the user is in Telegram or on
    // the lock screen; stop it on return so the session is not held forever.
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification
                                                    object:nil
                                                     queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) {
        KCStartKeepAlive();
    }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillEnterForegroundNotification
                                                    object:nil
                                                     queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) {
        KCStopKeepAlive();
    }];

    // The diagnostics classes live in KernalMenu; retry once the image has
    // finished initializing, and pick up a launch straight into background.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        KCInstallDiagnosticsGuard();
        KCSeedVendorLicense();
        if (UIApplication.sharedApplication.applicationState == UIApplicationStateBackground)
            KCStartKeepAlive();
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ KCInstallDiagnosticsGuard(); });
    dispatch_async(dispatch_get_main_queue(), ^{
        __block NSInteger ticks = 0;
        NSTimer *timer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                         repeats:YES
                                                           block:^(NSTimer *t) {
            BOOL done = NO;
            @try {
                done = KCInstallIfNeeded();
            } @catch (NSException *exception) {
                NSLog(@"[KernalCompatUI] tick failed: %@", exception.reason);
                done = YES;
            }
            if (done || ++ticks >= KCTickLimit) [t invalidate];
        }];
        (void)timer;
    });
}
