// KERNAL 5.16 exact-build plus runtime-capability compatibility adapter.
// iOS 27 beta 1-4 keep the verified legacy container path. The verified RC
// and later iOS 27 builds use AirLift only after every live capability gate.

typedef void *KId;
typedef void *KSEL;
typedef signed char KBOOL;
typedef long KInteger;
typedef unsigned long KSize;

#pragma clang diagnostic ignored "-Wincompatible-library-redeclaration"
extern KId objc_msgSend(KId, KSEL, ...);
extern int objc_sync_enter(KId);
extern int objc_sync_exit(KId);
extern void *dlsym(void *, const char *);

typedef KId (*KClassLookup)(const char *);
typedef KSEL (*KSelectorLookup)(const char *);
typedef void (*KCCompletion)(int, const char *, void *);
typedef void (*KCPrepareFn)(KCCompletion, void *);
typedef void (*KCStartVPNAndPrepareFn)(KCCompletion, void *);
typedef void (*KCVPNFn)(int);
typedef void (*KCInstallIOSFn)(void *);
typedef const char *(*KCContainerFn)(void);
typedef int (*KCIsReadyFn)(void);
typedef int (*KCReplaceFn)(const char *, const char *, const char *, char **);
typedef int (*KCRestoreFn)(char **);
typedef void (*KCFreeFn)(char *);
typedef void *(*KOpenFn)(const char *, int);
typedef int (*KSysctlByNameFn)(const char *, void *, KSize *, void *, KSize);
typedef int (*KStringCompareFn)(const char *, const char *);
typedef KId (*KGetAssociatedFn)(KId, const void *);
typedef void (*KSetAssociatedFn)(KId, const void *, KId, unsigned long);

extern KId FFKOriginalFreeFireDataContainer(KId, KSEL);
extern void FFKOriginalContainerResume(void);
extern KBOOL FFKOriginalReplaceShader(KId, KSEL, KInteger, KId *);
extern void FFKOriginalShaderResume(void);
extern KBOOL FFKOriginalReplaceCache(KId, KSEL, KId, KId *);
extern void FFKOriginalCacheResume(void);
extern void FFKOriginalActivate(KId, KSEL, KId);
extern void FFKOriginalActivateResume(void);
extern void FFKOriginalRestore(KId, KSEL, KId);
extern void FFKOriginalRestoreResume(void);
extern void FFKOriginalHandleURL(KId, KSEL, KId, KId);
extern void FFKOriginalHandleURLResume(void);
extern void FFKOriginalMainViewDidLoad(KId, KSEL);
extern void FFKOriginalMainViewDidLoadResume(void);

__asm__(
    ".section __TEXT,__text,regular,pure_instructions\n"
    ".private_extern _FFKOriginalFreeFireDataContainer\n"
    ".p2align 2\n"
    "_FFKOriginalFreeFireDataContainer:\n"
    "sub sp, sp, #0xd0\n"
    "b _FFKOriginalContainerResume\n"
    ".private_extern _FFKOriginalReplaceShader\n"
    ".p2align 2\n"
    "_FFKOriginalReplaceShader:\n"
    "sub sp, sp, #0xd0\n"
    "b _FFKOriginalShaderResume\n"
    ".private_extern _FFKOriginalReplaceCache\n"
    ".p2align 2\n"
    "_FFKOriginalReplaceCache:\n"
    "sub sp, sp, #0xd0\n"
    "b _FFKOriginalCacheResume\n"
    ".private_extern _FFKOriginalActivate\n"
    ".p2align 2\n"
    "_FFKOriginalActivate:\n"
    "sub sp, sp, #0x180\n"
    "b _FFKOriginalActivateResume\n"
    ".private_extern _FFKOriginalRestore\n"
    ".p2align 2\n"
    "_FFKOriginalRestore:\n"
    "sub sp, sp, #0x180\n"
    "b _FFKOriginalRestoreResume\n"
    ".private_extern _FFKOriginalHandleURL\n"
    ".p2align 2\n"
    "_FFKOriginalHandleURL:\n"
    "stp x24, x23, [sp, #-0x40]!\n"
    "b _FFKOriginalHandleURLResume\n"
    ".private_extern _FFKOriginalMainViewDidLoad\n"
    ".p2align 2\n"
    "_FFKOriginalMainViewDidLoad:\n"
    "sub sp, sp, #0x40\n"
    "b _FFKOriginalMainViewDidLoadResume\n"
);

#define K_HEAD_RELATIVE \
    "Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/" \
    "assetindexer.U6Zffc4YIR3DslNj3cXvYGAqz58~3D"
#define K_WEAPON_RELATIVE \
    "Documents/contentcache/Optional/ios/gameassetbundles/" \
    "shaders.P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D"

static void *KSymbol(const char *name) {
    return name ? dlsym((void *)(long)-2, name) : (void *)0;
}

typedef const char *(*KRouteFn)(int);
static const char *KHeadRelative(void) {
    KRouteFn function=(KRouteFn)KSymbol("KernalConfiguredAssetRelativePath");
    return function?function(0):K_HEAD_RELATIVE;
}
static const char *KWeaponRelative(void) {
    KRouteFn function=(KRouteFn)KSymbol("KernalConfiguredAssetRelativePath");
    return function?function(1):K_WEAPON_RELATIVE;
}

static KSEL KSelector(const char *name) {
    KSelectorLookup lookup = (KSelectorLookup)KSymbol("sel_registerName");
    return lookup && name ? lookup(name) : (KSEL)0;
}

static KId KClass(const char *name) {
    KClassLookup lookup = (KClassLookup)KSymbol("objc_getClass");
    return lookup && name ? lookup(name) : (KId)0;
}

static KId KMessage0(KId object, const char *name) {
    KSEL selector = KSelector(name);
    return object && selector
        ? ((KId(*)(KId, KSEL))objc_msgSend)(object, selector)
        : (KId)0;
}

static KId KString(const char *value) {
    KId cls = KClass("NSString");
    KSEL selector = KSelector("stringWithUTF8String:");
    return cls && selector && value
        ? ((KId(*)(KId, KSEL, const char *))objc_msgSend)(cls, selector, value)
        : (KId)0;
}

static KId KNumber(KInteger value) {
    KId cls = KClass("NSNumber");
    KSEL selector = KSelector("numberWithInteger:");
    return cls && selector
        ? ((KId(*)(KId, KSEL, KInteger))objc_msgSend)(cls, selector, value)
        : (KId)0;
}

static KInteger KIntegerValue(KId value) {
    KSEL selector = KSelector("integerValue");
    return value && selector
        ? ((KInteger(*)(KId, KSEL))objc_msgSend)(value, selector)
        : 0;
}

static KInteger KSystemMajorVersion(void) {
    KId device = KMessage0(KClass("UIDevice"), "currentDevice");
    return KIntegerValue(KMessage0(device, "systemVersion"));
}

static int KSystemBuildEquals(const char *expected) {
    KSysctlByNameFn sysctlFunction =
        (KSysctlByNameFn)KSymbol("sysctlbyname");
    KStringCompareFn compareFunction =
        (KStringCompareFn)KSymbol("strcmp");
    char build[64] = {0};
    KSize size = (KSize)sizeof(build);
    if (!expected || !sysctlFunction || !compareFunction ||
        sysctlFunction("kern.osversion", build, &size, 0, 0) != 0) {
        return 0;
    }
    build[sizeof(build) - 1] = 0;
    return compareFunction(build, expected) == 0;
}

static int KIOS27LegacyBuild(void) {
    if (KSystemMajorVersion() != 27) {
        return 0;
    }
    return KSystemBuildEquals("24A5355q") ||
           KSystemBuildEquals("24A5370h") ||
           KSystemBuildEquals("24A5380h") ||
           KSystemBuildEquals("24A5390f");
}

static int KIOS27VerifiedAirliftBuild(void) {
    return KSystemMajorVersion() == 27 && KSystemBuildEquals("24A435");
}

static const char *KUnsupportedBuildMessage(void) {
    return "CAPABILITY-PROBE-021: toca IOS para ejecutar la prueba en vivo; "
           "KERNAL no modificara archivos hasta que todos los puntos esten verdes.";
}

static KId KAssociated(KId object, const void *key) {
    KGetAssociatedFn function =
        (KGetAssociatedFn)KSymbol("objc_getAssociatedObject");
    return function && object ? function(object, key) : (KId)0;
}

static void KSetAssociated(KId object, const void *key, KId value) {
    KSetAssociatedFn function =
        (KSetAssociatedFn)KSymbol("objc_setAssociatedObject");
    if (function && object) {
        function(object, key, value, 1);
    }
}

static const char *KUTF8(KId string) {
    KSEL selector = KSelector("UTF8String");
    return string && selector
        ? ((const char *(*)(KId, KSEL))objc_msgSend)(string, selector)
        : (const char *)0;
}

static KId KAppend(KId root, const char *relative) {
    KSEL selector = KSelector("stringByAppendingPathComponent:");
    return root && relative && selector
        ? ((KId(*)(KId, KSEL, KId))objc_msgSend)(
              root, selector, KString(relative))
        : (KId)0;
}

static int KReadable(KId path) {
    KId manager = KMessage0(KClass("NSFileManager"), "defaultManager");
    KSEL selector = KSelector("isReadableFileAtPath:");
    return manager && path && selector
        ? ((KBOOL(*)(KId, KSEL, KId))objc_msgSend)(manager, selector, path)
        : 0;
}

// Diagnostic only: the existing two-file readability gate remains unchanged.
// Called only after that gate fails on iOS 26; never changes authorization.
static int KExists(KId path) {
    KId manager = KMessage0(KClass("NSFileManager"), "defaultManager");
    KSEL selector = KSelector("fileExistsAtPath:");
    return manager && path && selector
        ? ((KBOOL(*)(KId, KSEL, KId))objc_msgSend)(manager, selector, path)
        : 0;
}

static const char *KIOS26LegacyFailure(KId container) {
    if (!container || !KExists(container)) {
        return "IOS26-CONTAINER-001: el contenedor original no esta disponible.";
    }
    KId head = KAppend(container, KHeadRelative());
    if (!KReadable(head)) {
        return KExists(head)
            ? "IOS26-READ-002: fallo la lectura del archivo de avatar (assetindexer)."
            : "IOS26-FILE-002: el archivo de avatar (assetindexer) no esta disponible.";
    }
    KId weapon = KAppend(container, KWeaponRelative());
    if (!KReadable(weapon)) {
        return KExists(weapon)
            ? "IOS26-READ-003: fallo la lectura del archivo de armas (shaders)."
            : "IOS26-FILE-003: el archivo de armas (shaders) no esta disponible.";
    }
    // The files may change between validation and diagnosis. Stay failed closed.
    return "IOS26-READ-004: la validacion de lectura original fallo; vuelve a comprobar los archivos.";
}

static int KLegacyContainerValid(KId container) {
    return container && KReadable(KAppend(container, KHeadRelative())) &&
           KReadable(KAppend(container, KWeaponRelative()));
}

static KId KAssetManager(void) {
    return KMessage0(KClass("AssetManager"), "shared");
}

static KId KLegacyContainer(void) {
    KId manager = KAssetManager();
    return manager
        ? FFKOriginalFreeFireDataContainer(
              manager, KSelector("freeFireDataContainer"))
        : (KId)0;
}

typedef struct {
    void *isa;
    int flags;
    int reserved;
    void (*invoke)(void *, KBOOL, KId);
    void *descriptor;
} KResultBlock;

typedef struct {
    void *isa;
    int flags;
    int reserved;
    void (*invoke)(void *, KBOOL);
    void *descriptor;
} KURLBlock;

static KId KCopyObject(KId object) {
    KSEL selector = KSelector("copy");
    return object && selector
        ? ((KId(*)(KId, KSEL))objc_msgSend)(object, selector)
        : (KId)0;
}

static void KReleaseObject(KId object) {
    KSEL selector = KSelector("release");
    if (object && selector) {
        ((void(*)(KId, KSEL))objc_msgSend)(object, selector);
    }
}

static void KInvokeResult(KId block, int success, KId message) {
    KResultBlock *literal = (KResultBlock *)block;
    if (literal && literal->invoke) {
        literal->invoke(block, success ? 1 : 0, message);
    }
}

static void KInvokeURL(KId block, int success) {
    KURLBlock *literal = (KURLBlock *)block;
    if (literal && literal->invoke) {
        literal->invoke(block, success ? 1 : 0);
    }
}

static void *KBridgeSymbol(const char *name) {
    KOpenFn openFunction = (KOpenFn)KSymbol("dlopen");
    void *handle = openFunction ? openFunction(
        "@executable_path/Frameworks/KernalCompat.framework/KernalCompat", 2)
        : (void *)0;
    return handle && name ? dlsym(handle, name) : (void *)0;
}

static int KLoadBridge(void) {
    return KBridgeSymbol("KCPrepare") &&
           KBridgeSymbol("KCSetLocalDevVPN") &&
           KBridgeSymbol("KCStartVPNAndPrepare") &&
           KBridgeSymbol("KCInstallIOSButton") &&
           KBridgeSymbol("KCAirliftRuntimeReady") &&
           KBridgeSymbol("KCCurrentContainerPath") &&
           KBridgeSymbol("KCReplaceFile") &&
           KBridgeSymbol("KCRestoreAll") &&
           KBridgeSymbol("KCFreeString");
}

static int KRuntimeAirliftReady(void) {
    if (!KLoadBridge()) {
        return 0;
    }
    KCIsReadyFn ready =
        (KCIsReadyFn)KBridgeSymbol("KCAirliftRuntimeReady");
    return ready ? ready() : 0;
}

enum {
    KOperationNone = 0,
    KOperationActivate = 1,
    KOperationRestore = 2
};

static const void *KOperationKey(void) {
    return (const void *)(unsigned long)&KOperationKey;
}

static const void *KCompletionKey(void) {
    return (const void *)(unsigned long)&KCompletionKey;
}

static int KPendingOperation(KId manager) {
    return (int)KIntegerValue(KAssociated(manager, KOperationKey()));
}

static KId KPendingCompletion(KId manager) {
    return KAssociated(manager, KCompletionKey());
}

static void KClearPending(KId manager) {
    KSetAssociated(manager, KOperationKey(), (KId)0);
    KSetAssociated(manager, KCompletionKey(), (KId)0);
}

static void KSetLastError(const char *message) {
    KId manager = KAssetManager();
    KSEL selector = KSelector("setLastContainerError:");
    if (manager && selector) {
        ((void(*)(KId, KSEL, KId))objc_msgSend)(
            manager, selector, message ? KString(message) : (KId)0);
    }
}

static void KPrepared(int success, const char *message, void *context) {
    KId manager = (KId)context;
    KId completion = KPendingCompletion(manager);
    int operation = KPendingOperation(manager);
    if (!manager || !completion || operation == KOperationNone) {
        return;
    }
    if (!success) {
        KSetLastError(message);
        KInvokeResult(completion, 0,
                      KString(message ? message : "AIRLIFT_PREPARE_FAILED"));
        KClearPending(manager);
        return;
    }

    if (operation == KOperationActivate) {
        FFKOriginalActivate(manager, KSelector("activateWithCompletion:"),
                            completion);
        KClearPending(manager);
        return;
    }

    KCRestoreFn restore = (KCRestoreFn)KBridgeSymbol("KCRestoreAll");
    KCFreeFn freeString = (KCFreeFn)KBridgeSymbol("KCFreeString");
    KCVPNFn vpn = (KCVPNFn)KBridgeSymbol("KCSetLocalDevVPN");
    char *error = (char *)0;
    int result = restore ? restore(&error) : 1;
    const char *text = result == 0 ? "Restaurado correctamente" :
        (error ? error : "AIRLIFT_RESTORE_FAILED");
    KSetLastError(result == 0 ? (const char *)0 : text);
    KInvokeResult(completion, result == 0, KString(text));
    if (error && freeString) {
        freeString(error);
    }
    if (result == 0 && vpn) {
        vpn(0);
    }
    KClearPending(manager);
}

static void KBeginFallback(int operation, KId manager, KId completion) {
    objc_sync_enter(manager);
    if (KPendingOperation(manager) != KOperationNone) {
        KInvokeResult(completion, 0, KString("Ya hay una operacion en curso"));
        objc_sync_exit(manager);
        return;
    }
    if (!KLoadBridge()) {
        KInvokeResult(completion, 0,
                      KString("KERNAL_AIRLIFT_BRIDGE_UNAVAILABLE"));
        objc_sync_exit(manager);
        return;
    }
    KId copiedCompletion = KCopyObject(completion);
    KSetAssociated(manager, KOperationKey(), KNumber(operation));
    KSetAssociated(manager, KCompletionKey(), copiedCompletion);
    KReleaseObject(copiedCompletion);
    objc_sync_exit(manager);

    KCStartVPNAndPrepareFn startAndPrepare =
        (KCStartVPNAndPrepareFn)KBridgeSymbol("KCStartVPNAndPrepare");
    startAndPrepare(KPrepared, manager);
}

__attribute__((visibility("hidden"), noinline))
KId FFKFreeFireDataContainer(KId manager, KSEL command) {
    KId primary = (KId)0;
    KInteger major = KSystemMajorVersion();
    if (major < 27 || KIOS27LegacyBuild()) {
        primary = FFKOriginalFreeFireDataContainer(manager, command);
        if (KLegacyContainerValid(primary) || KIOS27LegacyBuild()) {
            return primary;
        }
        if (major == 26) {
            KSetLastError(KIOS26LegacyFailure(primary));
        }
    }
    if (major == 27 && KRuntimeAirliftReady()) {
        KCContainerFn containerFunction =
            (KCContainerFn)KBridgeSymbol("KCCurrentContainerPath");
        const char *container = containerFunction();
        if (container && *container) {
            return KString(container);
        }
    }
    if (major >= 27 && !KIOS27LegacyBuild() &&
        !KRuntimeAirliftReady()) {
        KSetLastError(KUnsupportedBuildMessage());
    }
    return primary;
}

static KBOOL KReplace(KId manager, KId sourceURL, const char *relative,
                      const char *backupKey, KId *errorOut) {
    (void)manager;
    (void)errorOut;
    if (!KLoadBridge()) {
        KSetLastError("KERNAL_AIRLIFT_BRIDGE_UNAVAILABLE");
        return 0;
    }
    KCContainerFn containerFunction =
        (KCContainerFn)KBridgeSymbol("KCCurrentContainerPath");
    KCReplaceFn replace = (KCReplaceFn)KBridgeSymbol("KCReplaceFile");
    KCFreeFn freeString = (KCFreeFn)KBridgeSymbol("KCFreeString");
    const char *container = containerFunction ? containerFunction() : 0;
    KId sourcePath = KMessage0(sourceURL, "path");
    KId targetPath = container ? KAppend(KString(container), relative) : (KId)0;
    const char *source = KUTF8(sourcePath);
    const char *target = KUTF8(targetPath);
    if (!source || !target) {
        KSetLastError("KERNAL_AIRLIFT_PATH_INVALID");
        return 0;
    }
    char *error = (char *)0;
    int result = replace ? replace(source, target, backupKey, &error) : 1;
    KSetLastError(result == 0 ? (const char *)0 :
                  (error ? error : "KERNAL_AIRLIFT_WRITE_FAILED"));
    if (error && freeString) {
        freeString(error);
    }
    return result == 0 ? 1 : 0;
}

__attribute__((visibility("hidden"), noinline))
KBOOL FFKReplaceShader(KId manager, KSEL command, KInteger option,
                       KId *errorOut) {
    KInteger major = KSystemMajorVersion();
    if (major < 27 || KIOS27LegacyBuild()) {
        KId primary = KLegacyContainer();
        if (KLegacyContainerValid(primary)) {
            return FFKOriginalReplaceShader(manager, command, option, errorOut);
        }
        if (major == 26) {
            KSetLastError(KIOS26LegacyFailure(primary));
            return 0;
        }
        if (KIOS27LegacyBuild()) {
            KSetLastError("IOS27-LEGACY-CONTAINER-019: el contenedor normal no esta disponible.");
            return 0;
        }
    }
    if (major != 27 || !KRuntimeAirliftReady()) {
        KSetLastError(KUnsupportedBuildMessage());
        return 0;
    }
    KSEL selector = KSelector("shaderReplacementURLForOption:");
    KId source = selector
        ? ((KId(*)(KId, KSEL, KInteger))objc_msgSend)(
              manager, selector, option)
        : (KId)0;
    return KReplace(manager, source, KWeaponRelative(), "weapon", errorOut);
}

__attribute__((visibility("hidden"), noinline))
KBOOL FFKReplaceCache(KId manager, KSEL command, KId zone, KId *errorOut) {
    KInteger major = KSystemMajorVersion();
    if (major < 27 || KIOS27LegacyBuild()) {
        KId primary = KLegacyContainer();
        if (KLegacyContainerValid(primary)) {
            return FFKOriginalReplaceCache(manager, command, zone, errorOut);
        }
        if (major == 26) {
            KSetLastError(KIOS26LegacyFailure(primary));
            return 0;
        }
        if (KIOS27LegacyBuild()) {
            KSetLastError("IOS27-LEGACY-CONTAINER-019: el contenedor normal no esta disponible.");
            return 0;
        }
    }
    if (major != 27 || !KRuntimeAirliftReady()) {
        KSetLastError(KUnsupportedBuildMessage());
        return 0;
    }
    KSEL selector = KSelector("cacheResReplacementURLForZone:");
    KId source = selector
        ? ((KId(*)(KId, KSEL, KId))objc_msgSend)(manager, selector, zone)
        : (KId)0;
    return KReplace(manager, source, KHeadRelative(), "head", errorOut);
}

__attribute__((visibility("hidden"), noinline))
void FFKActivate(KId manager, KSEL command, KId completion) {
    KInteger major = KSystemMajorVersion();
    if (major < 27 || KIOS27LegacyBuild()) {
        KId primary = KLegacyContainer();
        if (KLegacyContainerValid(primary)) {
            FFKOriginalActivate(manager, command, completion);
            return;
        }
        if (major == 26) {
            const char *message = KIOS26LegacyFailure(primary);
            KSetLastError(message);
            KInvokeResult(completion, 0, KString(message));
            return;
        }
        if (KIOS27LegacyBuild()) {
            const char *message =
                "IOS27-LEGACY-CONTAINER-019: el contenedor normal no esta disponible.";
            KSetLastError(message);
            KInvokeResult(completion, 0, KString(message));
            return;
        }
    }
    if (major != 27) {
        const char *message = KUnsupportedBuildMessage();
        KSetLastError(message);
        KInvokeResult(completion, 0, KString(message));
        return;
    }
    KBeginFallback(KOperationActivate, manager, completion);
}

__attribute__((visibility("hidden"), noinline))
void FFKRestore(KId manager, KSEL command, KId completion) {
    KInteger major = KSystemMajorVersion();
    if (major < 27 || KIOS27LegacyBuild()) {
        KId primary = KLegacyContainer();
        if (KLegacyContainerValid(primary)) {
            FFKOriginalRestore(manager, command, completion);
            return;
        }
        if (major == 26) {
            const char *message = KIOS26LegacyFailure(primary);
            KSetLastError(message);
            KInvokeResult(completion, 0, KString(message));
            return;
        }
        if (KIOS27LegacyBuild()) {
            const char *message =
                "IOS27-LEGACY-CONTAINER-019: el contenedor normal no esta disponible.";
            KSetLastError(message);
            KInvokeResult(completion, 0, KString(message));
            return;
        }
    }
    if (major != 27) {
        const char *message = KUnsupportedBuildMessage();
        KSetLastError(message);
        KInvokeResult(completion, 0, KString(message));
        return;
    }
    KBeginFallback(KOperationRestore, manager, completion);
}

__attribute__((visibility("hidden"), noinline))
void FFKMainViewDidLoad(KId controller, KSEL command) {
    FFKOriginalMainViewDidLoad(controller, command);
    if (KSystemMajorVersion() < 27) {
        return;
    }
    KCInstallIOSFn install =
        (KCInstallIOSFn)KBridgeSymbol("KCInstallIOSButton");
    if (install) {
        install(controller);
    }
}

static int KStringEqual(KId value, const char *text) {
    KSEL selector = KSelector("isEqualToString:");
    return value && selector
        ? ((KBOOL(*)(KId, KSEL, KId))objc_msgSend)(
              value, selector, KString(text))
        : 0;
}

__attribute__((visibility("hidden"), noinline))
void FFKHandleURL(KId manager, KSEL command, KId url, KId completion) {
    KId scheme = KMessage0(url, "scheme");
    KId host = KMessage0(url, "host");
    KId path = KMessage0(url, "path");
    KInteger pathLength = path
        ? ((KInteger(*)(KId, KSEL))objc_msgSend)(
              path, KSelector("length"))
        : 0;
    if (KStringEqual(scheme, "ffassets") && !host && pathLength <= 1) {
        KInvokeURL(completion, 1);
        return;
    }
    FFKOriginalHandleURL(manager, command, url, completion);
}
