#define KR_RANK_FIXTURE 1
#import <UIKit/UIKit.h>
#import <SceneKit/SceneKit.h>
BOOL KernalAppUpdateAccessBlocked(void){return NO;}
static void KWUpdate(UIView *host){}
#import "KernalLegacyFeedbackR48.m"
#import "KernalDefaults-r28.m"
#import "KernalGLB-r28.m"
#import "KernalRememberR20.m"
#import "KernalCharacter-r28.m"
static void Check(BOOL okay){if(!okay){fprintf(stderr,"PARTIAL_HISTORY_FAIL\n");exit(1);}}
@interface PartialCharacter:KCCharacter @end
@implementation PartialCharacter
-(void)loadClothing:(NSDictionary *)slots forUID:(NSString *)uid{}
@end
@interface Delegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow *window;
@property(nonatomic,strong)PartialCharacter *bridge;
@end
@implementation Delegate
-(BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options{
    self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];UIViewController *host=UIViewController.new;self.window.rootViewController=host;[self.window makeKeyAndVisible];
    NSString *uid=@"9000000001",*owner=KCCDigest([NSUUID.UUID.UUIDString dataUsingEncoding:NSUTF8StringEncoding]),*license=KCCDigest([@"fixture"dataUsingEncoding:NSUTF8StringEncoding]),*scope=KHScope(owner,license);
    [NSUserDefaults.standardUserDefaults setObject:uid forKey:@"FFAssets53.ActiveUID"];[NSUserDefaults.standardUserDefaults removeObjectForKey:@"FFAssets53.PendingUID"];
    KHUBind(host.view,owner,license,@"US",uid);self.bridge=PartialCharacter.new;self.bridge.controller=host;self.bridge.uid=uid;self.bridge.cacheOwner=owner;self.bridge.cacheLicense=license;
    NSDictionary *event=@{@"kind":@"profile",@"uid":uid,@"region":@"US",@"name":@"Fixture",@"stats":@{@"level":@5},@"slots":@{},@"partial":@YES};
    for(int i=0;i<10;i++)[self.bridge receiveNativeEvent:event];
    dispatch_async(KHQueue(),^{Check([KHSummary(scope,uid,@"US")[@"observations"]integerValue]==0);dispatch_async(dispatch_get_main_queue(),^{
        NSMutableDictionary *complete=event.mutableCopy;complete[@"partial"]=@NO;[self.bridge receiveNativeEvent:complete];
        dispatch_async(KHQueue(),^{Check([KHSummary(scope,uid,@"US")[@"observations"]integerValue]==1);dispatch_async(dispatch_get_main_queue(),^{
            for(int i=0;i<10;i++)[self.bridge receiveNativeEvent:complete];
            NSMutableDictionary *partial=event.mutableCopy;partial[@"stats"]=@{@"level":@6};[self.bridge receiveNativeEvent:partial];
            dispatch_async(KHQueue(),^{Check([KHSummary(scope,uid,@"US")[@"observations"]integerValue]==1);puts("PARTIAL_HISTORY_R53_PASS partials_not_saved=1 completion_saved_once=1 duplicate_events_not_saved=1 real_network=0");exit(0);});
        });});
    });});return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(Delegate.class));}}
