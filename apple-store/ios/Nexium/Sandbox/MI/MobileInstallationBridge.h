#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Container path for an installed app, straight from MobileInstallation's
/// metadata. No sandbox grant is involved: the lookup returns the path the
/// system already assigned, and `worse_query` grants access to that exact
/// path afterwards.
NSString *_Nullable MI_ContainerPathForBundleID(NSString *bundleID);

/// YES when the private lookup function answered at least one app.
BOOL MI_Available(void);

NS_ASSUME_NONNULL_END
