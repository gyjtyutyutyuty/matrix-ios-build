#ifndef KERNAL_RELEASE_CONSTANTS
#define KERNAL_RELEASE_CONSTANTS
#define KERNAL_RELEASE_REVISION 89
#define KERNAL_RELEASE_BUILD @"27545.89.18"
#define KERNAL_RELEASE_VARIANT @"ios27"
#endif

// 1 = a bundle whose digest does not match the owner's signed envelope blocks
// the app. That is only reachable for the byte-identical owner build, because
// any rebuild, re-sign or patch changes the digest. Local builds therefore run
// with 0: the verdict is still computed and logged, but it never blocks access
// and never raises the installation card. Fixtures define 1 to keep the
// enforced path covered.
#ifndef KERNAL_INTEGRITY_ENFORCED
#define KERNAL_INTEGRITY_ENFORCED 0
#endif
