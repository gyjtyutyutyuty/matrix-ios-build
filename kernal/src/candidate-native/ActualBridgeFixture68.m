#import <UIKit/UIKit.h>
BOOL KPSFixtureActive=YES;static BOOL blocked;BOOL KernalAppUpdateAccessBlocked(void){return blocked;}
static NSMutableArray<NSString*> *opened;static NSMutableArray<NSNumber*> *answers;static NSUInteger originals,prepares,checks,refreshes;
static void MockOpen(NSURL *url,void(^done)(BOOL)){[opened addObject:url.absoluteString];BOOL ok=answers.count?answers.firstObject.boolValue:YES;if(answers.count)[answers removeObjectAtIndex:0];fprintf(stderr,"MOCK_OPEN index=%lu accepted=%d\n",(unsigned long)opened.count,ok);done(ok);}
NSUserDefaults *KPSFixtureDefaults;NSString *KPSFixtureBinding;
#define KPS_TESTING 1
#define KPS_OPENER MockOpen
#import "KernalPrivacyR68.m"
@interface MainViewController:UIViewController @end
@implementation MainViewController @end
@interface KernalIOSCenterController:UITableViewController
@property(nonatomic,strong)NSArray<UILabel*> *progressStepLabels;
@property(nonatomic,strong)NSArray<NSString*> *fixturePhases;
-(void)refreshSummary;
-(void)prepareAutomatically;
@end
@implementation KernalIOSCenterController
-(void)prepareAutomatically{prepares++;}
-(void)refreshSummary{refreshes++;for(NSUInteger i=0;i<self.progressStepLabels.count&&i<self.fixturePhases.count;i++)self.progressStepLabels[i].text=self.fixturePhases[i];}
@end
@interface KernalCompatRuntime:NSObject
@property(nonatomic,strong)UINavigationController *iosCenterNavigation;
@property(nonatomic,weak)UIViewController *host;
@property(nonatomic)BOOL fullCheckRunning;
+(instancetype)shared;-(UIViewController*)topController;-(void)showPairingPIN:(NSString*)pin;
@end
@implementation KernalCompatRuntime
+(instancetype)shared{static id s;static dispatch_once_t once;dispatch_once(&once,^{s=self.new;});return s;}
-(UIViewController*)topController{UIViewController *c=self.host;while(c.presentedViewController)c=c.presentedViewController;return c;}
-(void)showPairingPIN:(NSString*)pin{originals++;if(UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;dispatch_async(dispatch_get_main_queue(),^{
 if(self.host.presentedViewController)return;
 UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Emparejar con KERNAL" message:[NSString stringWithFormat:@"PIN: %@\nAbre Ajustes > Privacidad y seguridad > Modo de desarrollador > Emparejar con KERNAL.",pin] preferredStyle:UIAlertControllerStyleAlert];
 [a addAction:[UIAlertAction actionWithTitle:@"Cerrar" style:UIAlertActionStyleDefault handler:nil]];[self.host presentViewController:a animated:NO completion:nil];
 });}
@end
static UIWindow *win;static MainViewController *host;static UIButton *tab;static KernalCompatRuntime *runtime;
static void Pump(double delay){NSDate *end=[NSDate dateWithTimeIntervalSinceNow:delay];while(end.timeIntervalSinceNow>0)[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:.01]];}
static void Check(BOOL value,const char *label){checks++;if(!value){fprintf(stderr,"GUIDANCE_R68_FAIL %s\n",label);exit(1);}}

static id Probe(void){return NSClassFromString(@"KernalActualActivityProbe");}
static NSUInteger Count(void){return((NSUInteger(*)(id,SEL))objc_msgSend)(Probe(),NSSelectorFromString(@"activeCount"));}
static NSString *PIN(void){return((id(*)(id,SEL))objc_msgSend)(Probe(),NSSelectorFromString(@"pin"));}
static UIBackgroundTaskIdentifier backgroundTask;
static void RunTests(void){
 NSString *frameworks=NSBundle.mainBundle.privateFrameworksPath;
 Check([[NSBundle bundleWithPath:[frameworks stringByAppendingPathComponent:@"KernalPairingHost.framework"]]load],"exact real host framework loads");
 Check([[NSBundle bundleWithPath:[frameworks stringByAppendingPathComponent:@"KernalActualProbe.framework"]]load],"actual ActivityKit probe loads");
 KPSFixtureDefaults=[[NSUserDefaults alloc]initWithSuiteName:@"com.kernal.fixture.bridge68.preferences"];KPSFixtureBinding=[@""stringByPaddingToLength:64 withString:@"a"startingAtIndex:0];[KPSGuidanceDefaults()setBool:YES forKey:KPSGuidanceKey()];
 opened=NSMutableArray.new;answers=NSMutableArray.new;host=MainViewController.new;win=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];win.rootViewController=host;[win makeKeyAndVisible];
 runtime=KernalCompatRuntime.shared;runtime.host=host;KernalIOSCenterController *center=[[KernalIOSCenterController alloc]initWithStyle:UITableViewStyleInsetGrouped];runtime.iosCenterNavigation=[[UINavigationController alloc]initWithRootViewController:center];[host addChildViewController:runtime.iosCenterNavigation];runtime.iosCenterNavigation.view.frame=host.view.bounds;[host.view addSubview:runtime.iosCenterNavigation.view];[runtime.iosCenterNavigation didMoveToParentViewController:host];
 NSMutableArray *labels=NSMutableArray.new;for(int i=0;i<4;i++){UILabel *l=UILabel.new;l.text=@"Pendiente";[center.view addSubview:l];[labels addObject:l];}center.progressStepLabels=labels;center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];
 tab=[UIButton buttonWithType:UIButtonTypeSystem];tab.tag=0x46535011;tab.selected=YES;[host.view addSubview:tab];[win layoutIfNeeded];Pump(.2);KPSInstall(host);runtime.fullCheckRunning=YES;[center refreshSummary];Pump(.15);
 KPSState *state=objc_getAssociatedObject(runtime,KPSStateKey);fprintf(stderr,"BRIDGE68_DIAG ready=%d phase=%d centerwindow=%d attempts=%lu manager=%d state=%s\n",KPSReady(runtime,state),KPSPhase2(runtime,center),center.viewIfLoaded.window!=nil,(unsigned long)0,KPIManager()!=nil,[KPSGet(KPIManager(),@"lastResult")UTF8String]?:"none");Check(state.pairingSession!=nil&&Count()==1,"native early hook starts REAL ActivityKit activity");Check(PIN().length==0,"waiting contains no PIN");Check(opened.count==0,"phase2 does not navigate to Settings");
 backgroundTask=[UIApplication.sharedApplication beginBackgroundTaskWithExpirationHandler:^{fprintf(stderr,"BRIDGE68_FAIL background budget expired\n");exit(2);}];
 printf("BRIDGE68_WAITING_READY\n");fflush(stdout);
 // External test runner puts ONLY the simulator Settings app in front.
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,6*NSEC_PER_SEC),dispatch_get_main_queue(),^{
  Check(UIApplication.sharedApplication.applicationState==UIApplicationStateBackground,"test actually runs behind simulator Settings");KPSFixtureActive=NO;[runtime showPairingPIN:@"123456"];
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
   Check(Count()==1&&[PIN()isEqual:@"123456"],"native BACKGROUND PIN delivered to actual ActivityKit payload");Check(opened.count==0&&Count()==1,"no Settings redirect or duplicate activity");printf("BRIDGE68_PIN_READY background=1 actual_activitykit=1\n");fflush(stdout);
   dispatch_after(dispatch_time(DISPATCH_TIME_NOW,10*NSEC_PER_SEC),dispatch_get_main_queue(),^{
    runtime.fullCheckRunning=NO;[center refreshSummary];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.25*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
     Check(state.pairingSession==nil,"native completion drops session on main queue");
     dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
      Check(Count()==0&&PIN().length==0,"system activity and PIN removed on completion");[KPSFixtureDefaults removePersistentDomainForName:@"com.kernal.fixture.bridge68.preferences"];[UIApplication.sharedApplication endBackgroundTask:backgroundTask];printf("BRIDGE68_PASS checks=%lu real_background=1 real_activitykit=1 synthetic_pin_only=1\n",(unsigned long)checks);fflush(stdout);exit(0);
     });
    });
   });
  });
 });
}
@interface BridgeApp:NSObject<UIApplicationDelegate>@property(nonatomic,strong)UIWindow *window;@end
@implementation BridgeApp
-(void)runFixture:(id)sender{RunTests();}
-(BOOL)application:(UIApplication*)app didFinishLaunchingWithOptions:(NSDictionary*)opts{[self performSelector:@selector(runFixture:) withObject:nil afterDelay:1];return YES;}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(BridgeApp.class));}}
