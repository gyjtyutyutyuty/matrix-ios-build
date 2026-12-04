// Alternating activation/deactivation gate. No game, network or license APIs.
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <fcntl.h>
#import <unistd.h>
#import <sys/stat.h>
#import <errno.h>

typedef void (^KAGCompletion)(BOOL, NSString *);
typedef NS_ENUM(NSInteger, KAGOperation) { KAGActivate = 1, KAGDeactivate = 2 };

@interface KAGOrder : NSObject
@property(nonatomic,strong) NSRecursiveLock *lock;
@property(nonatomic,copy) NSString *path;
@property(nonatomic,copy) NSString *state;
@property(nonatomic,copy) NSString *receipt;
@property(nonatomic) BOOL inFlight;
-(instancetype)initWithPath:(NSString *)path;
-(BOOL)allows:(KAGOperation)operation;
-(NSString *)begin:(KAGOperation)operation;
-(BOOL)finish:(NSString *)receipt operation:(KAGOperation)operation success:(BOOL)success;
@end

@implementation KAGOrder
-(instancetype)initWithPath:(NSString *)path {
    if (!(self=[super init])) return nil;
    _lock=NSRecursiveLock.new; _path=path; _state=@"inactive";
    struct stat st;
    if (lstat(path.fileSystemRepresentation,&st)==0) {
        // Corrupt/symlinked/pending receipts never re-arm activation.
        _state=@"uncertain";
        if (S_ISREG(st.st_mode) && st.st_size>0 && st.st_size<4096) {
            NSData *data=[NSData dataWithContentsOfFile:path];
            NSDictionary *record=data ? [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:nil error:nil] : nil;
            if ([record isKindOfClass:NSDictionary.class] && [record[@"version"] isEqual:@1]) {
                NSString *value=record[@"state"];
                if ([value isEqual:@"active"] || [value isEqual:@"inactive"]) _state=value;
            }
        }
    } else if (errno!=ENOENT) _state=@"uncertain";
    return self;
}
-(BOOL)save:(NSString *)value {
    NSString *directory=self.path.stringByDeletingLastPathComponent;
    if (![NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:nil]) return NO;
    struct stat st;
    if (lstat(directory.fileSystemRepresentation,&st)!=0 || !S_ISDIR(st.st_mode)) return NO;
    NSData *data=[NSPropertyListSerialization dataWithPropertyList:@{@"version":@1,@"state":value} format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
    if (!data) return NO;
    NSString *temporary=[directory stringByAppendingPathComponent:[@".activation-" stringByAppendingString:NSUUID.UUID.UUIDString]];
    int fd=open(temporary.fileSystemRepresentation,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0600);
    if (fd<0) return NO;
    const unsigned char *bytes=data.bytes; NSUInteger done=0; BOOL ok=YES;
    while (done<data.length) {
        ssize_t count=write(fd,bytes+done,data.length-done);
        if (count<0 && errno==EINTR) continue;
        if (count<=0) { ok=NO; break; }
        done+=(NSUInteger)count;
    }
    if (ok && fsync(fd)!=0) ok=NO;
    if (close(fd)!=0) ok=NO;
    if (ok && rename(temporary.fileSystemRepresentation,self.path.fileSystemRepresentation)!=0) ok=NO;
    if (!ok) unlink(temporary.fileSystemRepresentation);
    if (ok) {
        int parent=open(directory.fileSystemRepresentation,O_RDONLY|O_DIRECTORY);
        if (parent<0) ok=NO;
        else { if (fsync(parent)!=0) ok=NO; close(parent); }
    }
    return ok;
}
-(BOOL)allows:(KAGOperation)operation {
    [self.lock lock];
    BOOL allowed=!self.inFlight && (operation==KAGActivate ? [self.state isEqual:@"inactive"] : ![self.state isEqual:@"inactive"]);
    [self.lock unlock]; return allowed;
}
-(NSString *)begin:(KAGOperation)operation {
    [self.lock lock];
    if (![self allows:operation]) { [self.lock unlock]; return nil; }
    NSString *next=operation==KAGActivate ? @"activating" : @"deactivating";
    if (![self save:next]) { [self.lock unlock]; return nil; }
    self.inFlight=YES; self.receipt=NSUUID.UUID.UUIDString;
    NSString *result=self.receipt; [self.lock unlock]; return result;
}
-(BOOL)finish:(NSString *)receipt operation:(KAGOperation)operation success:(BOOL)success {
    [self.lock lock];
    if (!self.inFlight || ![self.receipt isEqual:receipt]) { [self.lock unlock]; return NO; }
    // A failed activation can have applied only part of the original operation.
    // Require an explicit successful deactivation before another activation.
    NSString *next=success ? (operation==KAGActivate ? @"active" : @"inactive") : @"uncertain";
    // The durable intent already blocks activation after a process interruption.
    // Keep a confirmed in-memory result even if the final state write fails.
    [self save:next];
    self.state=next; self.receipt=nil; self.inFlight=NO;
    [self.lock unlock]; return YES;
}
@end

static KAGOrder *KAGGate;
static void (*KAGOriginalActivate)(id,SEL,KAGCompletion);
static void (*KAGOriginalDeactivate)(id,SEL,KAGCompletion);
static BOOL (*KAGOriginalShortcut)(id,SEL,NSString *,KAGCompletion);
static void (*KAGOriginalUIActivate)(id,SEL);
static void (*KAGOriginalUIDeactivate)(id,SEL);

static id KAGManager(void) {
    Class cls=NSClassFromString(@"ActionManager"); SEL shared=NSSelectorFromString(@"shared");
    return cls && [cls respondsToSelector:shared] ? ((id(*)(id,SEL))objc_msgSend)(cls,shared) : nil;
}
static BOOL KAGBusy(id manager) {
    SEL selector=NSSelectorFromString(@"isOperating");
    return [manager respondsToSelector:selector] && ((BOOL(*)(id,SEL))objc_msgSend)(manager,selector);
}
static BOOL KAGUpdateIsBlocking(void){
    BOOL(*blocked)(void)=(BOOL(*)(void))dlsym(RTLD_DEFAULT,"KernalAppUpdateAccessBlocked");
    return blocked&&blocked();
}
static BOOL KAGAllowed(KAGOperation operation,id manager) { return !KAGUpdateIsBlocking() && !KAGBusy(manager) && [KAGGate allows:operation]; }

__attribute__((visibility("default"))) BOOL KernalActivationOrderCanUpdate(void) {
    return KAGGate && !KAGBusy(KAGManager()) && [KAGGate allows:KAGActivate];
}


static void KAGPerform(id manager,SEL command,KAGCompletion completion,KAGOperation operation,BOOL updateCleanup) {
    if(KAGUpdateIsBlocking()&&!updateCleanup){if(completion)completion(NO,@"Actualización obligatoria pendiente.");return;}
    NSString *receipt=KAGBusy(manager) ? nil : [KAGGate begin:operation];
    if (!receipt) {
        // UI/shortcut preflight normally makes repeated taps completely silent.
        // A direct caller still receives a failure to release its own busy UI.
        if (completion) completion(NO,@"No se ejecutó otra operación. Alterna Activar y Apagar.");
        return;
    }
    KAGCompletion wrapped=^(BOOL success,NSString *message) {
        if (![KAGGate finish:receipt operation:operation success:success]) return;
        if (completion) completion(success,message);
    };
    if (operation==KAGActivate) KAGOriginalActivate(manager,command,wrapped);
    else KAGOriginalDeactivate(manager,command,wrapped);
}
__attribute__((visibility("default"))) void KernalPrepareForAppUpdate(KAGCompletion completion){
    id manager=KAGManager();
    if(!manager||!KAGGate||!KAGOriginalDeactivate){if(completion)completion(NO,@"No se pudo preparar la actualización.");return;}
    if(!KAGBusy(manager)&&[KAGGate allows:KAGActivate]){if(completion)completion(YES,@"Listo para actualizar.");return;}
    KAGPerform(manager,NSSelectorFromString(@"restoreOriginalsWithCompletion:"),completion,KAGDeactivate,YES);
}
static void KAGActivateHook(id manager,SEL command,KAGCompletion completion) { KAGPerform(manager,command,completion,KAGActivate,NO); }
static void KAGDeactivateHook(id manager,SEL command,KAGCompletion completion) { KAGPerform(manager,command,completion,KAGDeactivate,NO); }
static void KAGUIActivateHook(id controller,SEL command) { if(KAGAllowed(KAGActivate,KAGManager())) KAGOriginalUIActivate(controller,command); }
static void KAGUIDeactivateHook(id controller,SEL command) { if(KAGAllowed(KAGDeactivate,KAGManager())) KAGOriginalUIDeactivate(controller,command); }
static BOOL KAGShortcutHook(id manager,SEL command,NSString *action,KAGCompletion completion) {
    if(KAGUpdateIsBlocking())return YES;
    if (![action isKindOfClass:NSString.class]) return KAGOriginalShortcut(manager,command,action,completion);
    NSString *lower=action.lowercaseString;
    // "desactivar" contains "activar"; route this existing off alias explicitly.
    BOOL offAlias=[lower containsString:@"desactivar"];
    KAGOperation operation=offAlias ? KAGDeactivate : [lower containsString:@"activar"] ? KAGActivate :
        ([lower containsString:@"apagar"] || [lower containsString:@"restaurar"] || [lower containsString:@"desactivar"] ? KAGDeactivate : 0);
    if (operation && !KAGAllowed(operation,manager)) return YES;
    return KAGOriginalShortcut(manager,command,offAlias?@"apagar":action,completion);
}
static BOOL KAGMethod(Class cls,NSString *name,BOOL blockArgument) {
    Method method=class_getInstanceMethod(cls,NSSelectorFromString(name));
    if (!method || method_getNumberOfArguments(method)!=(blockArgument?3:2)) return NO;
    char *result=method_copyReturnType(method); BOOL valid=result && !strcmp(result,"v"); free(result);
    if (blockArgument) { char *argument=method_copyArgumentType(method,2); valid=valid && argument && !strcmp(argument,"@?"); free(argument); }
    return valid;
}
static BOOL KAGInstall(void) {
    static BOOL installed=NO;
    @synchronized(KAGOrder.class) {
        if(installed)return YES;
        Class manager=NSClassFromString(@"ActionManager"),controller=NSClassFromString(@"MainViewController");
        SEL activate=NSSelectorFromString(@"activateWithCompletion:"),deactivate=NSSelectorFromString(@"restoreOriginalsWithCompletion:"),shortcut=NSSelectorFromString(@"handleShortcutAction:completion:");
        Method shortcutMethod=class_getInstanceMethod(manager,shortcut);
        if(!KAGMethod(manager,NSStringFromSelector(activate),YES) || !KAGMethod(manager,NSStringFromSelector(deactivate),YES) || !shortcutMethod || strcmp(method_getTypeEncoding(shortcutMethod),"B32@0:8@16@?24"))return NO;
        if(!KAGMethod(controller,@"handleActivar",NO) || !KAGMethod(controller,@"handleApagar",NO))return NO;
        if(!KAGGate) {
            NSString *support=NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,NSUserDomainMask,YES).firstObject;
            if(!support)return NO;
            KAGGate=[[KAGOrder alloc]initWithPath:[support stringByAppendingPathComponent:@"KERNAL/ActivationOrder-v1.plist"]];
        }
        KAGOriginalActivate=(void *)method_setImplementation(class_getInstanceMethod(manager,activate),(IMP)KAGActivateHook);
        KAGOriginalDeactivate=(void *)method_setImplementation(class_getInstanceMethod(manager,deactivate),(IMP)KAGDeactivateHook);
        KAGOriginalShortcut=(void *)method_setImplementation(shortcutMethod,(IMP)KAGShortcutHook);
        KAGOriginalUIActivate=(void *)method_setImplementation(class_getInstanceMethod(controller,NSSelectorFromString(@"handleActivar")),(IMP)KAGUIActivateHook);
        KAGOriginalUIDeactivate=(void *)method_setImplementation(class_getInstanceMethod(controller,NSSelectorFromString(@"handleApagar")),(IMP)KAGUIDeactivateHook);
        installed=YES;return YES;
    }
}

#ifndef KAG_FIXTURE
__attribute__((constructor)) static void KAGLoad(void) {
    @autoreleasepool {
        NSInteger major=NSProcessInfo.processInfo.operatingSystemVersion.majorVersion;
        if(major!=26 && major!=27)return;
        KAGInstall();
        [NSNotificationCenter.defaultCenter addObserverForName:@"UIApplicationDidFinishLaunchingNotification" object:nil queue:nil usingBlock:^(NSNotification *note){KAGInstall();}];
    }
}
#endif
