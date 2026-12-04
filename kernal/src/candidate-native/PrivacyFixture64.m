#import <UIKit/UIKit.h>
BOOL KPSFixtureActive=YES;static BOOL blocked;BOOL KernalAppUpdateAccessBlocked(void){return blocked;}
static NSMutableArray<NSString*> *opened;static NSMutableArray<NSNumber*> *answers;static NSUInteger originals,prepares,checks,refreshes;
static void MockOpen(NSURL *url,void(^done)(BOOL)){[opened addObject:url.absoluteString];BOOL ok=answers.count?answers.firstObject.boolValue:YES;if(answers.count)[answers removeObjectAtIndex:0];fprintf(stderr,"MOCK_OPEN index=%lu accepted=%d\n",(unsigned long)opened.count,ok);done(ok);}
#define KPS_TESTING 1
#define KPS_OPENER MockOpen
@interface KernalPairingIslandManager:NSObject
+(instancetype)sharedManager;-(BOOL)beginSession:(NSString*)s;-(void)updatePIN:(NSString*)pin session:(NSString*)s;-(void)endSession:(NSString*)s;-(BOOL)acceptsURL:(NSURL*)url session:(NSString*)s;-(NSString*)currentPINForSession:(NSString*)s;
@property(nonatomic)NSUInteger begins,updates,ends;@property(nonatomic,copy)NSString *session,*pin;
@end
@implementation KernalPairingIslandManager
+(instancetype)sharedManager{static id m;static dispatch_once_t o;dispatch_once(&o,^{m=[self new];});return m;}
-(BOOL)beginSession:(NSString*)s{self.begins++;self.session=s;return YES;}
-(void)updatePIN:(NSString*)pin session:(NSString*)s{if([s isEqual:self.session]){self.updates++;self.pin=pin;}}
-(void)endSession:(NSString*)s{if([s isEqual:self.session]){self.ends++;self.session=nil;self.pin=nil;}}
-(BOOL)acceptsURL:(NSURL*)url session:(NSString*)s{return[s isEqual:self.session]&&[url.absoluteString isEqual:[@"kernal-pairing://pairing/"stringByAppendingString:s.lowercaseString]];}
-(NSString*)currentPINForSession:(NSString*)s{return[s isEqual:self.session]?self.pin:nil;}
@end
#import "KernalPrivacyR64.m"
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
-(void)showPairingPIN:(NSString*)pin{originals++;dispatch_async(dispatch_get_main_queue(),^{
 if(self.host.presentedViewController)return;
 UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Emparejar con KERNAL" message:[NSString stringWithFormat:@"PIN: %@\nAbre Ajustes > Privacidad y seguridad > Modo de desarrollador > Emparejar con KERNAL.",pin] preferredStyle:UIAlertControllerStyleAlert];
 [a addAction:[UIAlertAction actionWithTitle:@"Cerrar" style:UIAlertActionStyleDefault handler:nil]];[self.host presentViewController:a animated:NO completion:nil];
 });}
@end
static UIWindow *win;static MainViewController *host;static UIButton *tab;static KernalCompatRuntime *runtime;
static void Pump(double delay){NSDate *end=[NSDate dateWithTimeIntervalSinceNow:delay];while(end.timeIntervalSinceNow>0)[NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:.01]];}
static void Check(BOOL value,const char *label){checks++;if(!value){fprintf(stderr,"PAIRING_R64_FAIL %s\n",label);exit(1);}}
static void Reset(void){
 [host dismissViewControllerAnimated:NO completion:nil];for(NSUInteger i=0;i<80&&host.presentedViewController;i++)Pump(.01);Check(host.presentedViewController==nil,"previous fixture alert dismissed");Pump(.1);blocked=NO;KPSFixtureActive=YES;host.view.hidden=NO;tab.selected=YES;
 runtime.iosCenterNavigation.view.hidden=NO;KPSState *s=objc_getAssociatedObject(runtime,KPSStateKey);KPIEnd(s);s.generation++;s.attempted=NO;s.phase2Pending=NO;runtime.fullCheckRunning=NO;KernalIOSCenterController *c=(id)runtime.iosCenterNavigation.viewControllers.firstObject;c.fixturePhases=@[@"Pendiente",@"Pendiente",@"Pendiente",@"Pendiente"];[c refreshSummary];[opened removeAllObjects];[answers removeAllObjects];
}
static UIAlertController *Alert(void){return(id)host.presentedViewController;}
static void RunTests(void){
 opened=NSMutableArray.new;answers=NSMutableArray.new;host=MainViewController.new;win=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];win.rootViewController=host;[win makeKeyAndVisible];Pump(.1);
 runtime=KernalCompatRuntime.shared;runtime.host=host;KernalIOSCenterController *center=[[KernalIOSCenterController alloc]initWithStyle:UITableViewStyleInsetGrouped];runtime.iosCenterNavigation=[[UINavigationController alloc]initWithRootViewController:center];[host addChildViewController:runtime.iosCenterNavigation];runtime.iosCenterNavigation.view.frame=host.view.bounds;[host.view addSubview:runtime.iosCenterNavigation.view];[runtime.iosCenterNavigation didMoveToParentViewController:host];
 NSMutableArray *labels=NSMutableArray.new;for(int i=0;i<4;i++){UILabel*l=UILabel.new;l.frame=CGRectMake(10,80+i*20,180,20);l.text=@"Pendiente";[center.view addSubview:l];[labels addObject:l];}center.progressStepLabels=labels;center.fixturePhases=@[@"Pendiente",@"Pendiente",@"Pendiente",@"Pendiente"];
 tab=[UIButton buttonWithType:UIButtonTypeSystem];tab.tag=0x46535011;tab.selected=YES;[host.view addSubview:tab];Pump(.1);KPSInstall(host);KPSInstall(host);

 Reset();runtime.fullCheckRunning=YES;center.fixturePhases=@[@"En curso",@"Pendiente",@"Pendiente",@"Pendiente"];[center refreshSummary];Pump(.1);Check(opened.count==0,"step1 does not leave app");
 center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];NSUInteger initialPIN=originals,initialRefresh=refreshes;[center refreshSummary];[center refreshSummary];Pump(.15);Check(opened.count==1,"step2 opens before PIN callback");Check(originals==initialPIN,"no PIN or pairing work synthesized");Check(refreshes==initialRefresh+2,"original summary invoked once per event");Check([center.progressStepLabels[1].text isEqual:@"En curso"],"does not mark step complete");
 [center refreshSummary];KPSFixtureActive=NO;Pump(.05);KPSFixtureActive=YES;[center refreshSummary];Pump(.15);Check(opened.count==1,"return from Settings does not leave again");
 [runtime showPairingPIN:@"123456"];Pump(1.1);Check(opened.count==1,"later PIN does not duplicate earlier redirect");Check([Alert().message containsString:@"PIN: 123456"],"later original PIN still available");
 Reset();center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];[center refreshSummary];Pump(.1);Check(opened.count==0,"cached labels without live workflow ignored");
 Reset();runtime.fullCheckRunning=YES;center.fixturePhases=@[@"Completado",@"Completado",@"En curso",@"Pendiente"];[center refreshSummary];Pump(.1);Check(opened.count==0,"step3 ignored");
 Reset();runtime.fullCheckRunning=YES;center.fixturePhases=@[@"Completado",@"Completado",@"Completado",@"Completado"];[center refreshSummary];Pump(.1);Check(opened.count==0,"completed workflow ignored");
 Reset();runtime.fullCheckRunning=YES;blocked=YES;center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];[center refreshSummary];Pump(.1);Check(opened.count==0,"step2 respects access block");
 Reset();runtime.fullCheckRunning=YES;KPSFixtureActive=NO;center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];[center refreshSummary];Pump(.1);Check(opened.count==0,"step2 background ignored");
 Reset();runtime.fullCheckRunning=YES;center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];[center refreshSummary];center.fixturePhases=@[@"Completado",@"Completado",@"En curso",@"Pendiente"];[center refreshSummary];Pump(.1);Check(opened.count==0,"queued step2 canceled by later phase");
 Reset();runtime.fullCheckRunning=YES;center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];[center refreshSummary];tab.selected=NO;Pump(.1);Check(opened.count==0,"queued step2 canceled by tab switch");
 Reset();runtime.fullCheckRunning=YES;center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];[center refreshSummary];KPSState *phaseState=objc_getAssociatedObject(runtime,KPSStateKey);phaseState.generation++;phaseState.phase2Pending=NO;Pump(.1);Check(opened.count==0,"stale workflow canceled");
 Reset();runtime.fullCheckRunning=YES;center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];[answers addObjectsFromArray:@[@NO,@NO,@NO]];[center refreshSummary];Pump(1.2);fprintf(stderr,"GUIDE_DIAG ready=%d owned=%d live=%d presenting=%d title=%s\n",KPSReady(runtime,objc_getAssociatedObject(runtime,KPSStateKey)),KPSOwnedPhase2(runtime,objc_getAssociatedObject(runtime,KPSStateKey),center),runtime.fullCheckRunning,host.presentedViewController!=nil,Alert().title.UTF8String?:"nil");Check(opened.count==3,"step2 bounded fallback without PIN");Check([Alert().title isEqual:@"Abre Configuración"],"step2 rejection displays manual guide");Check(runtime.fullCheckRunning,"opening Settings does not finish workflow");
 Reset();runtime.fullCheckRunning=YES;center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];[center prepareAutomatically];[center refreshSummary];Pump(.1);Check(opened.count==1,"new explicit workflow may redirect once");

 Reset();KernalPairingIslandManager *manager=[KernalPairingIslandManager sharedManager];NSUInteger b=manager.begins,u=manager.updates,e=manager.ends;
 runtime.fullCheckRunning=YES;center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];[center refreshSummary];Pump(.15);
 KPSState *island=objc_getAssociatedObject(runtime,KPSStateKey);NSString *session=island.pairingSession;
 Check(manager.begins==b+1&&session.length==36,"activity waiting begins before Settings");
 [center refreshSummary];[center refreshSummary];Pump(.15);Check(manager.begins==b+1,"repeated phase2 does not duplicate activity");
 KPSFixtureActive=NO;[runtime showPairingPIN:@"654321"];Pump(.15);Check(manager.updates==u+1&&[manager.pin isEqual:@"654321"],"PIN can update while Settings is foreground");KPSFixtureActive=YES;
 Check(!KPIAcceptURL([NSURL URLWithString:@"https://example.com"]),"unrelated URL not intercepted");
 Check(KPIAcceptURL([NSURL URLWithString:@"kernal-pairing://pairing/foreign"]),"invalid owned URL consumed");
 NSURL *own=[NSURL URLWithString:[@"kernal-pairing://pairing/"stringByAppendingString:session.lowercaseString]];NSUInteger beforeResume=originals;Check(KPIAcceptURL(own),"matching route accepted without PIN in URL");Pump(.15);Check(manager.begins==b+1,"resume never starts another pairing");Check(originals==beforeResume,"existing PIN alert is reused without duplicate modal");
 runtime.fullCheckRunning=NO;[center refreshSummary];Pump(.1);Check(manager.ends==e+1&&manager.pin==nil&&island.pairingSession==nil,"cancel clears activity and native session");
 Check(KPIAcceptURL(own),"expired owned route consumed safely");Pump(.1);Check(manager.begins==b+1,"expired route does not resurrect pairing");
 Reset();runtime.fullCheckRunning=YES;center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];[center refreshSummary];Pump(.15);[runtime showPairingPIN:@"123456"];Pump(.15);
 center.fixturePhases=@[@"Completado",@"Completado",@"En curso",@"Pendiente"];[center refreshSummary];Pump(.1);Check(manager.pin==nil&&island.pairingSession==nil,"phase3 clears PIN immediately");
 Reset();runtime.fullCheckRunning=YES;center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];[center refreshSummary];Pump(.15);b=manager.begins;blocked=YES;[center refreshSummary];Pump(.1);Check(manager.session==nil,"access block clears activity");Check(manager.begins==b,"blocked pairing does not start another activity");
 Reset();b=manager.begins;runtime.fullCheckRunning=YES;center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];[center refreshSummary];Pump(.15);[center prepareAutomatically];Check(manager.session==nil,"explicit new attempt clears previous PIN before native prepare");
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
 printf("PAIRING_R64_PASS checks=%lu originals=%lu prepares=%lu automatic_once=1 fallback=1 guidance=1 security=1 background=1 stale=1 clipboard=0 network=0 settings_changes=0\n",(unsigned long)checks,(unsigned long)originals,(unsigned long)prepares);fflush(stdout);exit(0);
}
@interface FixtureApp:NSObject<UIApplicationDelegate>@property(nonatomic,strong)UIWindow *window;@end
@implementation FixtureApp
-(void)runFixture:(id)sender{RunTests();}
-(BOOL)application:(UIApplication*)app didFinishLaunchingWithOptions:(NSDictionary*)opts{[self performSelector:@selector(runFixture:) withObject:nil afterDelay:.25];return YES;}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(FixtureApp.class));}}
