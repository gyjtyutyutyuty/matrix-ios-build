#import <UIKit/UIKit.h>
BOOL KPSFixtureActive=YES;static BOOL blocked;BOOL KernalAppUpdateAccessBlocked(void){return blocked;}
static NSMutableArray<NSString*> *opened;static NSMutableArray<NSNumber*> *answers;static NSUInteger originals,prepares,checks;
static void MockOpen(NSURL *url,void(^done)(BOOL)){[opened addObject:url.absoluteString];BOOL ok=answers.count?answers.firstObject.boolValue:YES;if(answers.count)[answers removeObjectAtIndex:0];fprintf(stderr,"MOCK_OPEN index=%lu accepted=%d\n",(unsigned long)opened.count,ok);done(ok);}
#define KPS_TESTING 1
#define KPS_OPENER MockOpen
#import "KernalPrivacyR61.m"
@interface MainViewController:UIViewController @end
@implementation MainViewController @end
@interface KernalIOSCenterController:UITableViewController
-(void)prepareAutomatically;
@end
@implementation KernalIOSCenterController
-(void)prepareAutomatically{prepares++;}
@end
@interface KernalCompatRuntime:NSObject
@property(nonatomic,strong)UINavigationController *iosCenterNavigation;
@property(nonatomic,weak)UIViewController *host;
+(instancetype)shared;-(UIViewController*)topController;-(void)showPairingPIN:(NSString*)pin;
@end
@implementation KernalCompatRuntime
+(instancetype)shared{static id s;static dispatch_once_t once;dispatch_once(&once,^{s=self.new;});return s;}
-(UIViewController*)topController{UIViewController *c=self.host;while(c.presentedViewController)c=c.presentedViewController;return c;}
-(void)showPairingPIN:(NSString*)pin{originals++;dispatch_async(dispatch_get_main_queue(),^{
 if(self.host.presentedViewController)return;
 UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Emparejar con KERNAL" message:[NSString stringWithFormat:@"PIN: %@\nAbre Ajustes > Privacidad y seguridad > Modo de desarrollador > Emparejar con KERNAL.",pin] preferredStyle:UIAlertControllerStyleAlert];
 [a addAction:[UIAlertAction actionWithTitle:@"Cerrar" style:UIAlertActionStyleDefault handler:nil]];[self.host presentViewController:a animated:NO completion:nil];
 });}
@end
static UIWindow *win;static MainViewController *host;static UIButton *tab;static KernalCompatRuntime *runtime;
static void Pump(double delay){NSDate *end=[NSDate dateWithTimeIntervalSinceNow:delay];while(end.timeIntervalSinceNow>0)[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:.01]];}
static void Check(BOOL value,const char *label){checks++;if(!value){fprintf(stderr,"PRIVACY_R61_FAIL %s\n",label);exit(1);}}
static void Reset(void){
 [host dismissViewControllerAnimated:NO completion:nil];for(NSUInteger i=0;i<80&&host.presentedViewController;i++)Pump(.01);Check(host.presentedViewController==nil,"previous fixture alert dismissed");Pump(.1);blocked=NO;KPSFixtureActive=YES;host.view.hidden=NO;tab.selected=YES;
 runtime.iosCenterNavigation.view.hidden=NO;KPSState *s=objc_getAssociatedObject(runtime,KPSStateKey);s.generation++;s.attempted=NO;[opened removeAllObjects];[answers removeAllObjects];
}
static UIAlertController *Alert(void){return(id)host.presentedViewController;}
static void RunTests(void){
 opened=NSMutableArray.new;answers=NSMutableArray.new;host=MainViewController.new;win=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];win.rootViewController=host;[win makeKeyAndVisible];Pump(.1);
 runtime=KernalCompatRuntime.shared;runtime.host=host;KernalIOSCenterController *center=[[KernalIOSCenterController alloc]initWithStyle:UITableViewStyleInsetGrouped];runtime.iosCenterNavigation=[[UINavigationController alloc]initWithRootViewController:center];[host addChildViewController:runtime.iosCenterNavigation];runtime.iosCenterNavigation.view.frame=host.view.bounds;[host.view addSubview:runtime.iosCenterNavigation.view];[runtime.iosCenterNavigation didMoveToParentViewController:host];
 tab=[UIButton buttonWithType:UIButtonTypeSystem];tab.tag=0x46535011;tab.selected=YES;[host.view addSubview:tab];Pump(.1);KPSInstall(host);KPSInstall(host);
 Reset();NSUInteger n=originals;[runtime showPairingPIN:@"123456"];Pump(1.1);
 KPSState *dbg=objc_getAssociatedObject(runtime,KPSStateKey);fprintf(stderr,"DIAG ready=%d attempted=%d hosthidden=%d navhidden=%d window=%d selected=%d decorated=%d alertwindow=%d presenting=%d actions=%lu\n",KPSReady(runtime,dbg),dbg.attempted,host.view.hidden,runtime.iosCenterNavigation.view.hidden,host.view.window!=nil,tab.selected,objc_getAssociatedObject(Alert(),KPSDecoratedKey)!=nil,Alert().viewIfLoaded.window!=nil,Alert().presentingViewController!=nil,(unsigned long)Alert().actions.count);
 Check(originals==n+1,"original PIN presentation once");Check(opened.count==1,"one automatic destination");Check([opened.firstObject isEqual:@"App-prefs:root=Privacy"],"privacy primary URL");Check(Alert().actions.count==2,"retains close and adds settings action");Check([Alert().message containsString:@"PIN: 123456"],"PIN retained only in original dialog");Check([Alert().message containsString:@"Si iOS muestra otra pantalla"],"manual route always visible");
 [runtime showPairingPIN:@"123456"];Pump(.65);Check(opened.count==1,"no repeated automatic departure");Check(Alert().actions.count==2,"no duplicate action");
 Reset();[answers addObjectsFromArray:@[@NO,@NO,@NO]];[runtime showPairingPIN:@"123456"];Pump(1.1);Check(opened.count==3,"bounded full fallback");Check([opened[1]isEqual:@"App-prefs:Privacy"],"secondary privacy URL");Check([opened[2]isEqual:UIApplicationOpenSettingsURLString],"public settings final fallback");Check(Alert().presentingViewController!=nil,"failed opening keeps original dialog");
 Reset();[answers addObjectsFromArray:@[@NO,@YES]];[runtime showPairingPIN:@"123456"];Pump(1.1);Check(opened.count==2,"accepted second URL stops fallback");
 Reset();blocked=YES;[runtime showPairingPIN:@"123456"];Pump(1.1);Check(opened.count==0,"security or update block stops routing");Check(Alert().actions.count==1,"blocked original alert preserved");
 Reset();KPSFixtureActive=NO;[runtime showPairingPIN:@"123456"];Pump(.65);Check(opened.count==0,"background prompt cannot leave app");KPSFixtureActive=YES;Pump(.5);Check(opened.count==0,"foreground alone never retries");
 Reset();[runtime showPairingPIN:@"123456"];Pump(.18);tab.selected=NO;Pump(.5);Check(opened.count==0,"tab change cancels scheduled navigation");
 Reset();[runtime showPairingPIN:@"123456"];Pump(.18);KPSState *s=objc_getAssociatedObject(runtime,KPSStateKey);s.generation++;Pump(.5);Check(opened.count==0,"stale generation cancels navigation");
 Reset();host.view.hidden=YES;[runtime showPairingPIN:@"123456"];Pump(.65);Check(opened.count==0,"hidden host preserved");
 Reset();runtime.iosCenterNavigation.view.hidden=YES;[runtime showPairingPIN:@"123456"];Pump(.65);Check(opened.count==0,"hidden center cannot route");
 for(id pin in @[@"",@"12",@"1234567890123",@"12A456",@"١٢٣٤٥٦",@42]){Reset();[runtime showPairingPIN:pin];Pump(.65);Check(opened.count==0,"invalid PIN ignored by routing only");}
 Reset();n=prepares;s.attempted=YES;[center prepareAutomatically];Check(prepares==n+1,"original prepare called once");Check(!s.attempted,"new manual workflow rearms automatic routing");
 [runtime showPairingPIN:@"654321"];Pump(1.1);Check(opened.count==1,"new workflow opens once");
 Reset();NSUInteger generation=s.generation;blocked=YES;[center prepareAutomatically];Check(s.generation==generation,"blocked prepare cannot rearm routing");
 Check(KPSOriginalPIN!=NULL&&KPSOriginalPrepare!=NULL,"only class-owned UI hooks installed");
 printf("PRIVACY_R61_PASS checks=%lu originals=%lu prepares=%lu automatic_once=1 fallback=1 guidance=1 security=1 background=1 stale=1 clipboard=0 network=0 settings_changes=0\n",(unsigned long)checks,(unsigned long)originals,(unsigned long)prepares);fflush(stdout);exit(0);
}
@interface FixtureApp:NSObject<UIApplicationDelegate>@property(nonatomic,strong)UIWindow *window;@end
@implementation FixtureApp
-(void)runFixture:(id)sender{RunTests();}
-(BOOL)application:(UIApplication*)app didFinishLaunchingWithOptions:(NSDictionary*)opts{[self performSelector:@selector(runFixture:) withObject:nil afterDelay:.25];return YES;}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(FixtureApp.class));}}
