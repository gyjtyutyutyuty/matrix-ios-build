#import <UIKit/UIKit.h>
BOOL KPSFixtureActive=YES;static BOOL blocked;BOOL KernalAppUpdateAccessBlocked(void){return blocked;}
static NSMutableArray<NSString*> *opened;static NSMutableArray<NSNumber*> *answers;static NSUInteger originals,prepares,checks,refreshes;
static void MockOpen(NSURL *url,void(^done)(BOOL)){[opened addObject:url.absoluteString];BOOL ok=answers.count?answers.firstObject.boolValue:YES;if(answers.count)[answers removeObjectAtIndex:0];fprintf(stderr,"MOCK_OPEN index=%lu accepted=%d\n",(unsigned long)opened.count,ok);done(ok);}
NSUserDefaults *KPSFixtureDefaults;NSString *KPSFixtureBinding;
#define KPS_TESTING 1
#define KPS_OPENER MockOpen
@interface KernalPairingIslandManager:NSObject
+(instancetype)sharedManager;-(BOOL)beginSession:(NSString*)s;-(void)updatePIN:(NSString*)pin session:(NSString*)s;-(void)endSession:(NSString*)s;-(BOOL)acceptsURL:(NSURL*)url session:(NSString*)s;-(NSString*)currentPINForSession:(NSString*)s;
@property(nonatomic)NSUInteger begins,updates,ends,failStarts;@property(nonatomic,copy)NSString *session,*pin;
@end
@implementation KernalPairingIslandManager
+(instancetype)sharedManager{static id m;static dispatch_once_t o;dispatch_once(&o,^{m=[self new];});return m;}
-(BOOL)beginSession:(NSString*)s{self.begins++;if(self.failStarts){self.failStarts--;return NO;}self.session=s;return YES;}
-(void)updatePIN:(NSString*)pin session:(NSString*)s{if([s isEqual:self.session]){self.updates++;self.pin=pin;}}
-(void)endSession:(NSString*)s{if([s isEqual:self.session]){self.ends++;self.session=nil;self.pin=nil;}}
-(BOOL)acceptsURL:(NSURL*)url session:(NSString*)s{return[s isEqual:self.session]&&[url.absoluteString isEqual:[@"kernal-pairing://pairing/"stringByAppendingString:s.lowercaseString]];}
-(NSString*)currentPINForSession:(NSString*)s{return[s isEqual:self.session]?self.pin:nil;}
@end
#import "KernalPrivacyR67.m"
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
static void Check(BOOL value,const char *label){checks++;if(!value){fprintf(stderr,"GUIDANCE_R67_FAIL %s\n",label);exit(1);}}
static void Reset(void){
 [host dismissViewControllerAnimated:NO completion:nil];for(NSUInteger i=0;i<80&&host.presentedViewController;i++)Pump(.01);Check(host.presentedViewController==nil,"previous fixture alert dismissed");Pump(.1);[KPSFixtureDefaults removePersistentDomainForName:@"com.kernal.fixture.guidance67.preferences"];KPSFixtureBinding=[@"" stringByPaddingToLength:64 withString:@"a" startingAtIndex:0];blocked=NO;KPSFixtureActive=YES;host.view.hidden=NO;tab.selected=YES;
 runtime.iosCenterNavigation.view.hidden=NO;KPSState *s=objc_getAssociatedObject(runtime,KPSStateKey);KPIEnd(s);s.generation++;s.attempted=NO;s.islandAttempts=0;s.islandClosed=NO;KernalPairingIslandManager.sharedManager.failStarts=0;runtime.fullCheckRunning=NO;KernalIOSCenterController *c=(id)runtime.iosCenterNavigation.viewControllers.firstObject;c.fixturePhases=@[@"Pendiente",@"Pendiente",@"Pendiente",@"Pendiente"];[c refreshSummary];[opened removeAllObjects];[answers removeAllObjects];
}
static UIAlertController *Alert(void){return(id)host.presentedViewController;}
static void Phase2(KernalIOSCenterController *center){runtime.fullCheckRunning=YES;center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];[center refreshSummary];}
static void Fresh(KernalIOSCenterController *center){Phase2(center);[runtime showPairingPIN:@"123456"];Pump(.85);}
static void RunTests(void){
 KPSFixtureDefaults=[[NSUserDefaults alloc]initWithSuiteName:@"com.kernal.fixture.guidance67.preferences"];
 opened=NSMutableArray.new;answers=NSMutableArray.new;host=MainViewController.new;win=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];win.rootViewController=host;[win makeKeyAndVisible];Pump(.1);
 runtime=KernalCompatRuntime.shared;runtime.host=host;KernalIOSCenterController *center=[[KernalIOSCenterController alloc]initWithStyle:UITableViewStyleInsetGrouped];runtime.iosCenterNavigation=[[UINavigationController alloc]initWithRootViewController:center];[host addChildViewController:runtime.iosCenterNavigation];runtime.iosCenterNavigation.view.frame=host.view.bounds;[host.view addSubview:runtime.iosCenterNavigation.view];[runtime.iosCenterNavigation didMoveToParentViewController:host];
 NSMutableArray *labels=NSMutableArray.new;for(int i=0;i<4;i++){UILabel*l=UILabel.new;l.frame=CGRectMake(10,80+i*20,180,20);l.text=@"Pendiente";[center.view addSubview:l];[labels addObject:l];}center.progressStepLabels=labels;center.fixturePhases=@[@"Pendiente",@"Pendiente",@"Pendiente",@"Pendiente"];
 tab=[UIButton buttonWithType:UIButtonTypeSystem];tab.tag=0x46535011;tab.selected=YES;[host.view addSubview:tab];Pump(.1);KPSInstall(host);KPSInstall(host);
 KernalPairingIslandManager *manager=KernalPairingIslandManager.sharedManager;KPSState *state=objc_getAssociatedObject(runtime,KPSStateKey);
 Reset();NSUInteger b=manager.begins, p=prepares,n=originals,f=refreshes;
 [center prepareAutomatically];Phase2(center);for(int i=0;i<20;i++)[center refreshSummary];Pump(.65);
 Check(opened.count==0,"saved pairing step2 NEVER redirects");Check(manager.begins==b+1&&manager.pin==nil,"early waiting activity starts once without Settings navigation or stored PIN");Check(prepares==p+1&&originals==n&&refreshes==f+21,"one native preparation and each original refresh preserved");Check([center.progressStepLabels[1].text isEqual:@"En curso"],"no fabricated success");Check(![KPSGuidanceDefaults() boolForKey:KPSGuidanceKey()],"no guidance flag from status alone");
 [runtime showPairingPIN:@"123456"];Pump(.85);
 Check(opened.count==1&&[opened.firstObject isEqual:@"App-prefs:"],"one root Settings attempt on first real PIN");Check([KPSGuidanceDefaults() boolForKey:KPSGuidanceKey()],"one-time guidance claimed before open");Check(manager.begins==b+1&&[manager.pin isEqual:@"123456"],"actual PIN starts island once");Check(Alert().actions.count==2&&[Alert().message containsString:@"PIN: 123456"],"native PIN dialog preserved with manual button");Check([Alert().message containsString:@"Primera vinculación"],"first-use guidance accurate");
 [runtime showPairingPIN:@"123456"];[center refreshSummary];Pump(.65);Check(opened.count==1&&manager.begins==b+1,"repeat PIN and summary coalesced");Check(Alert().actions.count==2,"manual button not duplicated");
 KPSFixtureActive=NO;Pump(.05);KPSFixtureActive=YES;[center refreshSummary];Pump(.5);Check(opened.count==1,"return does not open Settings again");
 NSString *key=KPSGuidanceKey();Reset();[KPSGuidanceDefaults() setBool:YES forKey:key];b=manager.begins;
 [center prepareAutomatically];Fresh(center);Check(opened.count==0,"durable guidance survives state reset and new native attempt");Check(manager.begins==b+1,"real re-pairing PIN still gets island");Check([Alert().message containsString:@"solo si necesitas emparejar"],"repeat pairing retains manual instructions");
 KPSTryOpen(runtime,state,NO);Check(opened.count==1,"manual Settings action remains available for revoked pairing");
 [center prepareAutomatically];Check(state.pairingSession==nil,"new native attempt clears previous PIN session");[center refreshSummary];Pump(.1);Check(opened.count==1,"new prepare cannot rearm durable auto guidance");
 Reset();[answers addObject:@NO];Fresh(center);Check(opened.count==1,"rejected Settings scheme has no app-specific fallback or retry chain");Check([Alert().message containsString:@"hazlo manualmente"]&&Alert().presentingViewController!=nil,"rejection preserves PIN and manual route");[runtime showPairingPIN:@"123456"];Pump(.6);Check(opened.count==1,"rejection still recorded as guidance shown");
 Reset();Phase2(center);[runtime showPairingPIN:@"123456"];Pump(.16);tab.selected=NO;Pump(.6);Check(opened.count==0,"tab change cancels automatic departure");Check(![KPSGuidanceDefaults() boolForKey:KPSGuidanceKey()],"canceled timer does not consume first-use hint");
 Reset();Phase2(center);[runtime showPairingPIN:@"123456"];Pump(.16);state.generation++;Pump(.6);Check(opened.count==0,"stale generation cannot redirect");
 Reset();Phase2(center);[runtime showPairingPIN:@"123456"];Pump(.16);runtime.fullCheckRunning=NO;[center refreshSummary];Pump(.6);Check(opened.count==0&&state.pairingSession==nil,"native cancellation cancels redirect and island");
 Reset();Phase2(center);[runtime showPairingPIN:@"123456"];Pump(.16);center.fixturePhases=@[@"Completado",@"Completado",@"En curso",@"Pendiente"];[center refreshSummary];Pump(.6);Check(opened.count==0&&manager.pin==nil,"fast cached completion cancels pending guidance");
 Reset();blocked=YES;Fresh(center);Check(opened.count==0&&state.pairingSession==nil,"access block preserves security");Check(Alert().actions.count==1,"blocked native alert not decorated");
 Reset();KPSFixtureActive=NO;Fresh(center);Check(opened.count==0&&state.pairingSession==nil,"background callback never opens Settings or creates activity");KPSFixtureActive=YES;Pump(.6);Check(opened.count==0,"foreground itself does not retry");
 Reset();host.view.hidden=YES;Fresh(center);Check(opened.count==0,"hidden host cannot route");
 Reset();runtime.iosCenterNavigation.view.hidden=YES;Fresh(center);Check(opened.count==0,"hidden center cannot route");
 Reset();[runtime showPairingPIN:@"123456"];Pump(.8);Check(opened.count==0&&state.pairingSession==nil,"PIN outside native pairing phase ignored by guidance");
 Reset();center.fixturePhases=@[@"Completado",@"En curso",@"Pendiente",@"Pendiente"];[center refreshSummary];[runtime showPairingPIN:@"123456"];Pump(.8);Check(opened.count==0,"stale cached phase labels insufficient");
 for(id pin in @[@"",@"12",@"1234567890123",@"12A456",@"١٢٣٤٥٦",@42]){Reset();Phase2(center);[runtime showPairingPIN:pin];Pump(.7);Check(opened.count==0&&manager.pin==nil,"invalid PIN cannot redirect or populate the early activity");}
 for(id binding in @[@"",@"short",[@"" stringByPaddingToLength:64 withString:@"g" startingAtIndex:0],@42]){Reset();KPSFixtureBinding=binding;Fresh(center);Check(opened.count==0&&KPSGuidanceKey()==nil,"invalid installation identity suppresses automatic guidance");KPSTryOpen(runtime,state,NO);Check(opened.count==1,"manual route works without storing unscoped preference");}
 Reset();[KPSGuidanceDefaults() setBool:YES forKey:KPSGuidanceKey()];KPSFixtureBinding=[@"" stringByPaddingToLength:64 withString:@"b" startingAtIndex:0];Fresh(center);Check(opened.count==1,"guidance scoped to installation identity");
 Reset();b=manager.begins;Fresh(center);NSString *session=state.pairingSession;NSUInteger before=originals;
 Check(!KPIAcceptURL([NSURL URLWithString:@"https://example.com"]),"unrelated URL forwarded");Check(KPIAcceptURL([NSURL URLWithString:@"kernal-pairing://pairing/foreign"]),"foreign owned URL consumed safely");
 NSURL *own=[NSURL URLWithString:[@"kernal-pairing://pairing/"stringByAppendingString:session.lowercaseString]];Check(KPIAcceptURL(own),"own island route accepted");Pump(.2);Check(originals==before&&manager.begins==b+1&&opened.count==1,"island resume reuses existing dialog without new session or navigation");
 KPSFixtureActive=NO;NSUInteger updates=manager.updates;[runtime showPairingPIN:@"654321"];Pump(.2);Check(manager.updates==updates+1&&[manager.pin isEqual:@"654321"]&&manager.begins==b+1&&opened.count==1,"existing island receives native PIN changes in background without new activity or redirect");KPSFixtureActive=YES;
 runtime.fullCheckRunning=NO;[center refreshSummary];Check(state.pairingSession==nil&&manager.pin==nil,"completion clears ephemeral PIN");Check(KPIAcceptURL(own),"expired route consumed");Pump(.1);Check(manager.begins==b+1,"expired route cannot resurrect pairing");
 Reset();b=prepares;blocked=YES;NSUInteger generation=state.generation;[center prepareAutomatically];Check(prepares==b+1&&state.generation==generation,"blocked prepare still invokes original once without rearming");
 Reset();b=manager.begins;Phase2(center);Check(manager.begins==b+1&&state.pairingSession!=nil,"system activity is ready BEFORE native PIN presentation");KPSFixtureActive=NO;[runtime showPairingPIN:@"654321"];Pump(.25);Check([manager.pin isEqual:@"654321"]&&manager.begins==b+1&&opened.count==0,"late background PIN reaches existing island without Settings jump");KPSFixtureActive=YES;runtime.fullCheckRunning=NO;[center refreshSummary];Check(state.pairingSession==nil&&manager.pin==nil,"late PIN cleared on real workflow end");
 Reset();b=manager.begins;manager.failStarts=1;Phase2(center);for(int i=0;i<10;i++)[center refreshSummary];Check(manager.begins==b+1&&state.pairingSession==nil,"failed system start is not treated as active and summaries never spin retry");[runtime showPairingPIN:@"123456"];Pump(.85);Check(manager.begins==b+2&&[manager.pin isEqual:@"123456"],"actual PIN gets one bounded recovery attempt while foreground");[runtime showPairingPIN:@"123456"];Pump(.2);Check(manager.begins==b+2,"successful recovery never duplicates system activity");
 Reset();b=manager.begins;manager.failStarts=4;Fresh(center);Check(manager.begins==b+2&&state.pairingSession==nil&&[Alert().message containsString:@"PIN: 123456"],"unavailable ActivityKit preserves original PIN dialog and two-attempt cap");[runtime showPairingPIN:@"123456"];Pump(.2);[center refreshSummary];Check(manager.begins==b+2,"permanent system rejection cannot loop");
 Reset();b=manager.begins;Phase2(center);runtime.fullCheckRunning=NO;[center refreshSummary];Phase2(center);[runtime showPairingPIN:@"123456"];Pump(.25);Check(manager.begins==b+1&&state.pairingSession==nil,"ended activity cannot be resurrected by stale callbacks");
 Check(KPSOriginalPIN!=NULL&&KPSOriginalPrepare!=NULL&&KPSOriginalSummary!=NULL,"class-owned UI hooks preserved");
 [KPSFixtureDefaults removePersistentDomainForName:@"com.kernal.fixture.guidance67.preferences"];
 printf("GUIDANCE_R67_PASS checks=%lu originals=%lu prepares=%lu saved_pair_no_redirect=1 root_only=1 durable_once=1 security=1 cancellation=1 island_resume=1 clipboard=0 network=0 settings_changes=0\n",(unsigned long)checks,(unsigned long)originals,(unsigned long)prepares);fflush(stdout);exit(0);
}
@interface FixtureApp:NSObject<UIApplicationDelegate>@property(nonatomic,strong)UIWindow *window;@end
@implementation FixtureApp
-(void)runFixture:(id)sender{RunTests();}
-(BOOL)application:(UIApplication*)app didFinishLaunchingWithOptions:(NSDictionary*)opts{[self performSelector:@selector(runFixture:) withObject:nil afterDelay:.25];return YES;}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(FixtureApp.class));}}
