// BileEscape — multi-strategy MCM sandbox escape for iOS 27.x
// Adapted for Bile from KAMUI / Gester (sasobhabha/Gester, MIT, (c) KAMUI project)
// plus bad_query research by forcequitOS (GPL). Engine extracts only the
// escape layer (BQCore) — MobileGestalt / PosterBoard code omitted.
//
// Strategies tried in order by BileEscape():
//   1. class13 + part-domain traversal (no group, older 27.0.x)
//   2. class7 part-directory symlink (needs any app group — read dynamically)
//   3. class2 staged symlink (no group, safe — temp files inside own Caches)
//   4. class2 subpath symlink (no group, safe)
//   5. class2 parent symlink (opt-in — renames own Library, may crash)
//   6. class12 geod traversal (no group, older builds)
#pragma once
#import <Foundation/Foundation.h>

extern NSString * const BileEscapeErrorDomain;

// Dynamic group: reads com.apple.security.application-groups from the
// running app's own SecTask entitlements (no hardcoded identifier).
NSString *BileEscapeGroupID(void);
NSArray<NSString *> *BileEscapeGroupIDs(void);

// Returns a sandbox-extension handle >= 0 on success, or a negative error.
int64_t BileEscape(NSString *target);
void BileEndEscape(int64_t handle);

// Class-2 parent fallback (off by default — some builds kill the app when
// Library is moved). Enable only when no app group is available.
BOOL BileClass2ParentEnabled(void);
void BileSetClass2ParentEnabled(BOOL on);
