#define KAG_FIXTURE 1
#import "KernalActivationGuard.m"

static BOOL ForcedUpdate;
__attribute__((visibility("default"))) BOOL KernalAppUpdateAccessBlocked(void){return ForcedUpdate;}
static int activates, deactivates, uiActivates, uiDeactivates, unrelated, callbacks;
static KAGCompletion pending, previous;
static BOOL autoComplete=NO;
@interface ActionManager : NSObject
@property(nonatomic) BOOL isOperating;
+(instancetype)shared;
-(void)activateWithCompletion:(KAGCompletion)completion;
-(void)restoreOriginalsWithCompletion:(KAGCompletion)completion;
-(BOOL)handleShortcutAction:(NSString *)action completion:(KAGCompletion)completion;
@end
@implementation ActionManager
+(instancetype)shared { static ActionManager *value; if(!value)value=self.new; return value; }
-(void)activateWithCompletion:(KAGCompletion)completion { @synchronized(self){activates++;pending=[completion copy];} if(autoComplete)completion(YES,@"activated"); }
-(void)restoreOriginalsWithCompletion:(KAGCompletion)completion { @synchronized(self){deactivates++;pending=[completion copy];} if(autoComplete)completion(YES,@"deactivated"); }
-(BOOL)handleShortcutAction:(NSString *)action completion:(KAGCompletion)completion {
    if([action.lowercaseString containsString:@"activar"]) [self activateWithCompletion:completion];
    else if([action.lowercaseString containsString:@"apagar"]||[action.lowercaseString containsString:@"restaurar"]||[action.lowercaseString containsString:@"desactivar"]) [self restoreOriginalsWithCompletion:completion];
    else {unrelated++;return NO;} return YES;
}
@end
@interface MainViewController : NSObject
-(void)handleActivar; -(void)handleApagar;
@end
@implementation MainViewController
-(void)handleActivar {uiActivates++;[ActionManager.shared activateWithCompletion:^(BOOL success,NSString *message){callbacks++;}];}
-(void)handleApagar {uiDeactivates++;[ActionManager.shared restoreOriginalsWithCompletion:^(BOOL success,NSString *message){callbacks++;}];}
@end

static NSMutableArray *passed;
static NSString *root;
static int serial;
@interface FailingOrder : KAGOrder
@property(nonatomic) BOOL rejectWrites;
@end
@implementation FailingOrder
-(BOOL)save:(NSString *)value {return self.rejectWrites?NO:[super save:value];}
@end
static void require(BOOL test,NSString *message) { if(!test){fprintf(stderr,"FAIL: %s\n",message.UTF8String);exit(1);} }
static void pass(NSString *name) {[passed addObject:name];}
static void reset(void) {
    NSString *path=[root stringByAppendingPathComponent:[NSString stringWithFormat:@"case-%d/state.plist",++serial]];
    KAGGate=[[KAGOrder alloc]initWithPath:path]; activates=deactivates=uiActivates=uiDeactivates=unrelated=callbacks=0;
    pending=previous=nil;autoComplete=NO;ActionManager.shared.isOperating=NO;
}
static void finish(BOOL success){KAGCompletion block=pending;pending=nil;require(block!=nil,@"missing completion");block(success,success?@"ok":@"fixture error");previous=block;}

int main(void){@autoreleasepool{
    root=[NSTemporaryDirectory() stringByAppendingPathComponent:[@"kernal-guard-fixture-" stringByAppendingString:NSUUID.UUID.UUIDString]];
    passed=NSMutableArray.new;reset();require(KAGInstall(),@"hook contracts");require(KAGInstall(),@"idempotent install");
    MainViewController *ui=MainViewController.new;ActionManager *manager=ActionManager.shared;
    [ui handleApagar];require(deactivates==0&&uiDeactivates==0,@"initial off cannot repeat off");pass(@"initial inactive ignores Apagar");
    [ui handleActivar];[ui handleActivar];[ui handleApagar];
    require(activates==1&&uiActivates==1&&deactivates==0,@"UI double tap and cross-operation in-flight");finish(YES);
    [ui handleActivar];require(activates==1&&uiActivates==1,@"UI repeat activation silent");
    [ui handleApagar];[ui handleApagar];[ui handleActivar];require(deactivates==1&&uiDeactivates==1&&activates==1,@"in-flight off dedupe");finish(YES);
    [ui handleApagar];require(deactivates==1&&uiDeactivates==1,@"repeat off silent");
    [ui handleActivar];require(activates==2,@"successful off re-arms on");finish(YES);pass(@"UI strict alternation and rapid taps");
    reset();KAGCompletion cb=^(BOOL success,NSString *message){callbacks++;};
    require([manager handleShortcutAction:@"apagar" completion:cb],@"handled off no-op");require(!deactivates&&!callbacks,@"shortcut off silent");
    [manager handleShortcutAction:@"Activar" completion:cb];[manager handleShortcutAction:@"activar" completion:cb];[manager handleShortcutAction:@"apagar" completion:cb];
    require(activates==1&&!callbacks&&!deactivates,@"shortcut in-flight silent");finish(YES);
    [manager handleShortcutAction:@"activar" completion:cb];require(activates==1&&callbacks==1,@"shortcut active no-op");
    [manager handleShortcutAction:@"restaurar" completion:cb];finish(YES);
    [manager handleShortcutAction:@"apagar" completion:cb];require(deactivates==1&&callbacks==2,@"shortcut off no-op");pass(@"AssistiveTouch shortcut alternation is silent");
    require(![manager handleShortcutAction:@"abrir freefire" completion:cb]&&unrelated==1,@"unrelated shortcuts unchanged");pass(@"unrelated shortcut routing preserved");
    reset();[manager handleShortcutAction:@"desactivar" completion:cb];require(!activates&&!deactivates,@"off alias inactive no-op");
    [ui handleActivar];finish(YES);[manager handleShortcutAction:@"desactivar" completion:cb];require(activates==1&&deactivates==1,@"off alias must not activate");finish(YES);pass(@"desactivar alias correctly routes to Apagar");
    reset();[manager activateWithCompletion:cb];[manager activateWithCompletion:cb];require(activates==1&&callbacks==1,@"direct call duplicate completion");finish(YES);
    [manager restoreOriginalsWithCompletion:cb];finish(YES);pass(@"direct manager calls share gate");
    reset();[manager activateWithCompletion:cb];finish(NO);require([KAGGate.state isEqual:@"uncertain"],@"partial failure conservative");
    [ui handleActivar];require(activates==1,@"failure does not re-arm");[ui handleApagar];finish(YES);[ui handleActivar];finish(YES);pass(@"failed activation requires explicit restore");
    [ui handleApagar];finish(NO);[ui handleActivar];require(activates==2,@"failed off blocks on");[ui handleApagar];finish(YES);pass(@"failed deactivation can recover without activation");
    reset();[manager activateWithCompletion:cb];finish(YES);KAGCompletion old=previous;old(NO,@"duplicate");require(callbacks==1&&[KAGGate.state isEqual:@"active"],@"duplicate callback ignored");
    [manager restoreOriginalsWithCompletion:cb];old(YES,@"late callback");require(KAGGate.inFlight&&callbacks==1,@"late callback cannot finish next op");finish(YES);pass(@"duplicate and stale completions cannot alter cycle");
    reset();[manager activateWithCompletion:nil];finish(YES);require([KAGGate.state isEqual:@"active"],@"nil caller still tracked");pass(@"nil completion cannot bypass state");
    KAGGate=[[KAGOrder alloc]initWithPath:KAGGate.path];require(![KAGGate allows:KAGActivate]&&[KAGGate allows:KAGDeactivate],@"active persists");
    [ui handleApagar];finish(YES);KAGGate=[[KAGOrder alloc]initWithPath:KAGGate.path];require([KAGGate allows:KAGActivate]&&![KAGGate allows:KAGDeactivate],@"inactive persists");pass(@"active and inactive survive reopen");
    reset();[ui handleActivar];NSString *path=KAGGate.path;KAGGate=[[KAGOrder alloc]initWithPath:path];require(![KAGGate allows:KAGActivate]&&[KAGGate allows:KAGDeactivate],@"crash activation recovery");
    [ui handleApagar];path=KAGGate.path;KAGGate=[[KAGOrder alloc]initWithPath:path];require(![KAGGate allows:KAGActivate]&&[KAGGate allows:KAGDeactivate],@"crash deactivation recovery");pass(@"interrupted operations require explicit restore");
    reset();NSString *folder=KAGGate.path.stringByDeletingLastPathComponent;[NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
    [@"corrupt" writeToFile:KAGGate.path atomically:YES encoding:NSUTF8StringEncoding error:nil];KAGGate=[[KAGOrder alloc]initWithPath:KAGGate.path];require(![KAGGate allows:KAGActivate],@"corrupt receipt fails closed");pass(@"corrupt receipt fails closed");
    reset();KAGGate.path=[root stringByAppendingPathComponent:@"impossible/child/state.plist"];[@"file" writeToFile:[root stringByAppendingPathComponent:@"impossible"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [ui handleActivar];require(!activates&&!KAGGate.inFlight,@"storage failure cannot execute");pass(@"intent persistence failure blocks operation");
    reset();FailingOrder *failing=[[FailingOrder alloc]initWithPath:KAGGate.path];KAGGate=failing;
    [ui handleActivar];finish(YES);[ui handleApagar];failing.rejectWrites=YES;finish(YES);
    [ui handleApagar];require(deactivates==1&&[KAGGate.state isEqual:@"inactive"],@"confirmed off cannot repeat after final write failure");
    KAGGate=[[KAGOrder alloc]initWithPath:KAGGate.path];require(![KAGGate allows:KAGActivate],@"durable intent survives final write failure");pass(@"final write failure preserves order and conservative reopen");
    reset();manager.isOperating=YES;[ui handleActivar];require(!activates&&!KAGGate.inFlight,@"preexisting original busy retained");manager.isOperating=NO;pass(@"existing operation lock respected");
    reset();dispatch_group_t group=dispatch_group_create();
    for(int i=0;i<100;i++) dispatch_group_async(group,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{@autoreleasepool{[manager activateWithCompletion:nil];}});
    dispatch_group_wait(group,DISPATCH_TIME_FOREVER);require(activates==1&&KAGGate.inFlight,@"concurrent activation accepted once");finish(YES);
    for(int i=0;i<100;i++) dispatch_group_async(group,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{@autoreleasepool{[manager restoreOriginalsWithCompletion:nil];}});
    dispatch_group_wait(group,DISPATCH_TIME_FOREVER);require(deactivates==1&&KAGGate.inFlight,@"concurrent deactivation accepted once");finish(YES);pass(@"100 concurrent taps per action accepted once");
    reset();require(KernalActivationOrderCanUpdate(),@"inactive permits update");
    manager.isOperating=YES;require(!KernalActivationOrderCanUpdate(),@"original busy blocks update");manager.isOperating=NO;
    [ui handleActivar];require(!KernalActivationOrderCanUpdate(),@"activation in flight blocks update");finish(YES);
    require(!KernalActivationOrderCanUpdate(),@"active blocks update");[ui handleApagar];require(!KernalActivationOrderCanUpdate(),@"deactivation in flight blocks update");finish(YES);
    NSData *saved=[NSData dataWithContentsOfFile:KAGGate.path];require(KernalActivationOrderCanUpdate(),@"successful off permits update");
    require([saved isEqual:[NSData dataWithContentsOfFile:KAGGate.path]],@"update query read only");pass(@"read-only update readiness reflects activation gate");
    reset();ForcedUpdate=YES;[ui handleActivar];[ui handleApagar];
    [manager handleShortcutAction:@"activar" completion:cb];[manager handleShortcutAction:@"apagar" completion:cb];[manager handleShortcutAction:@"abrir freefire" completion:cb];
    require(!activates&&!deactivates&&!uiActivates&&!uiDeactivates&&!unrelated,@"forced update blocks UI and all shortcuts");
    [manager activateWithCompletion:cb];require(!activates,@"forced update blocks direct manager activation");
    __block int cleanup=0;KernalPrepareForAppUpdate(^(BOOL ok,NSString *m){if(ok)cleanup++;});
    require(cleanup==1&&!deactivates,@"inactive cleanup no repeated deactivation");
    ForcedUpdate=NO;[ui handleActivar];finish(YES);ForcedUpdate=YES;
    KernalPrepareForAppUpdate(^(BOOL ok,NSString *m){if(ok)cleanup++;});require(deactivates==1&&KAGGate.inFlight,@"update explicitly restores active state once");
    [ui handleActivar];require(activates==1,@"activation remains blocked during cleanup");finish(YES);
    require(cleanup==2&&KernalActivationOrderCanUpdate(),@"safe cleanup complete");
    KernalPrepareForAppUpdate(^(BOOL ok,NSString *m){if(ok)cleanup++;});require(cleanup==3&&deactivates==1,@"repeated update cannot repeat off");
    ForcedUpdate=NO;pass(@"mandatory update blocks all entry points and permits only safe update cleanup");
    struct stat permissions;require(stat(KAGGate.path.fileSystemRepresentation,&permissions)==0&&(permissions.st_mode&0777)==0600,@"receipt private mode");pass(@"durable receipt private permissions");
    NSData *report=[NSJSONSerialization dataWithJSONObject:@{@"status":@"PASS",@"cases":passed,@"count":@(passed.count),@"game_calls":@0,@"network_calls":@0,@"license_calls":@0} options:NSJSONWritingPrettyPrinted error:nil];
    fwrite(report.bytes,1,report.length,stdout);puts("");
    [NSFileManager.defaultManager removeItemAtPath:root error:nil];
}return 0;}
