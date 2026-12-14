#import "MobileInstallationBridge.h"
#import <dlfcn.h>

/// MobileInstallationLookup returns every installed app's metadata, including
/// the data container path, without asking for file access. It is the one
/// source that still answers when the container manager refuses the lookup and
/// LaunchServices hands back no URL.
static NSDictionary<NSString *, NSDictionary *> *MIAllApps(void) {
    static NSDictionary<NSString *, NSDictionary *> *cache;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        void *framework = dlopen(
            "/System/Library/PrivateFrameworks/MobileInstallation.framework/MobileInstallation",
            RTLD_LAZY | RTLD_LOCAL
        );
        void *lookup = dlsym(RTLD_DEFAULT, "MobileInstallationLookup");
        if (!lookup && framework) {
            lookup = dlsym(framework, "MobileInstallationLookup");
        }
        if (!lookup) {
            cache = @{};
            return;
        }

        // The accepted option set changed across releases; the first one that
        // answers with a dictionary wins, exactly like the reference client.
        NSArray<NSDictionary *> *optionSets = @[
            @{@"ApplicationType": @"Any"},
            @{@"ApplicationType": @"User"},
            @{@"ApplicationType": @"System"},
            @{},
        ];
        for (NSDictionary *options in optionSets) {
            NSDictionary *apps = ((NSDictionary *(*)(NSDictionary *, void *))lookup)(options, NULL);
            if ([apps isKindOfClass:[NSDictionary class]] && apps.count > 0) {
                cache = apps;
                return;
            }
        }
        cache = @{};
    });
    return cache;
}

BOOL MI_Available(void) {
    return MIAllApps().count > 0;
}

NSString *MI_ContainerPathForBundleID(NSString *bundleID) {
    if (bundleID.length == 0) return nil;
    NSDictionary *info = MIAllApps()[bundleID];
    if (![info isKindOfClass:[NSDictionary class]]) return nil;

    for (NSString *key in @[@"Container", @"DataContainer", @"DataContainerURL",
                            @"ContainerPath", @"SandboxPath"]) {
        id value = info[key];
        if ([value isKindOfClass:[NSURL class]]) return [(NSURL *)value path];
        if ([value isKindOfClass:[NSString class]] && [(NSString *)value length] > 0) {
            return value;
        }
    }
    return nil;
}
