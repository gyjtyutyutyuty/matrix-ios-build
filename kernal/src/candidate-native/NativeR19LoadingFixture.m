#include <unistd.h>
#import "KernalLoadingR19.m"

static double firstDelay=-1,secondDelay=-1,started;
static int originalCalls,mainCreated,unrelatedCalls;
static IMP realAnimation;
static void Assert(BOOL yes,const char *why){if(!yes){fprintf(stderr,"R19_FAIL %s\n",why);exit(1);}}
static void Spy(id cls,SEL sel,double duration,double delay,UIViewAnimationOptions options,id animations,id completion){
 const void *invoke=KLInvoke(animations);
 if(invoke==KLFirstAnimation)firstDelay=delay;
 if(invoke==KLSecondAnimation)secondDelay=delay;
 ((void(*)(id,SEL,double,double,UIViewAnimationOptions,id,id))realAnimation)(cls,sel,duration,delay,options,animations,completion);
}
@interface LoginViewController:UIViewController
@property(nonatomic,strong)UIView *loadingOverlay,*progressBarTrack,*progressBarFill,*preparedMain;
@property(nonatomic)BOOL serverFinished,serverSuccess,transitionTriggered;
- (void)handleLogin;
- (void)executeSuccessTransition;
@end
@implementation LoginViewController
- (void)viewDidLoad {
 [super viewDidLoad];self.view.backgroundColor=UIColor.blackColor;
 self.loadingOverlay=[[UIView alloc]initWithFrame:self.view.bounds];self.loadingOverlay.backgroundColor=UIColor.blackColor;[self.view addSubview:self.loadingOverlay];
 self.progressBarTrack=[[UIView alloc]initWithFrame:CGRectMake(40,350,230,4)];[self.loadingOverlay addSubview:self.progressBarTrack];
 self.progressBarFill=[[UIView alloc]initWithFrame:CGRectMake(0,0,0,4)];self.progressBarFill.backgroundColor=UIColor.whiteColor;[self.progressBarTrack addSubview:self.progressBarFill];
}
- (void)handleLogin {
 self.transitionTriggered=NO;self.serverFinished=NO;self.serverSuccess=NO;self.progressBarFill.frame=CGRectMake(0,0,0,4);
}
- (void)executeSuccessTransition {
 originalCalls++;if(self.transitionTriggered||!self.serverFinished||!self.serverSuccess)return;self.transitionTriggered=YES;
 self.preparedMain=[[UIView alloc]initWithFrame:self.view.bounds];self.preparedMain.backgroundColor=UIColor.blueColor;
 [self.view insertSubview:self.preparedMain belowSubview:self.loadingOverlay];mainCreated++;
 void(^first)(void)=^{self.loadingOverlay.alpha=0;};
 void(^second)(void)=^{self.preparedMain.transform=CGAffineTransformIdentity;};
 // Fixture native blocks stand in for the two input-binary blocks whose exact
 // production offsets are independently checked before compilation.
 KLFirstAnimation=KLInvoke(first);KLSecondAnimation=KLInvoke(second);
 [UIView animateWithDuration:.35 delay:.05 options:0 animations:first completion:^(BOOL done){[self.loadingOverlay removeFromSuperview];}];
 [UIView animateWithDuration:.45 delay:.15 options:0 animations:second completion:nil];
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.2*NSEC_PER_SEC)),dispatch_get_main_queue(),^{self.preparedMain.tag=42;});
}
@end
@interface FixtureDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow *window;
@end
@implementation FixtureDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
 self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];LoginViewController *login=LoginViewController.new;self.window.rootViewController=login;[self.window makeKeyAndVisible];
 Method animation=class_getClassMethod(UIView.class,@selector(animateWithDuration:delay:options:animations:completion:));realAnimation=method_setImplementation(animation,(IMP)Spy);KLInstall();
 [login handleLogin];Assert(object_getClass(login.progressBarFill)==KLNativeLoadingFillR19.class,"original fill reused");
 login.progressBarFill.frame=CGRectMake(0,0,230,4);Assert(fabs(login.progressBarFill.frame.size.width-207)<.01,"native portion ends at90 not100");
 [login executeSuccessTransition];Assert(mainCreated==0&&!objc_getAssociatedObject(login,KLStartedKey),"pending auth unchanged");
 login.serverFinished=YES;[login executeSuccessTransition];Assert(mainCreated==0,"failed auth unchanged");
 login.serverSuccess=YES;started=CACurrentMediaTime();[login executeSuccessTransition];
 Assert(mainCreated==1&&fabs(firstDelay-5.05)<.001&&fabs(secondDelay-5.15)<.001,"both native transitions exactly plus5");
 Assert(login.preparedMain.window&&login.loadingOverlay.superview==login.view,"main prepares behind same overlay");
 [login executeSuccessTransition];Assert(mainCreated==1,"duplicate success not repeated");
 [UIView animateWithDuration:.01 delay:0 options:0 animations:^{unrelatedCalls++;} completion:nil];Assert(unrelatedCalls==1,"unrelated animation unchanged");
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(1*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
  Assert(login.preparedMain.tag==42&&login.loadingOverlay.superview==login.view,"preparation runs while waiting");
  CALayer *presentation=login.progressBarFill.layer.presentationLayer;
  Assert(presentation&&presentation.bounds.size.width>207&&presentation.bounds.size.width<230,"bar advances during extra wait");
 });
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(4.8*NSEC_PER_SEC)),dispatch_get_main_queue(),^{Assert(login.loadingOverlay.superview!=nil,"no early reveal");});
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(5.8*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
  Assert(login.loadingOverlay.superview==nil&&login.preparedMain.tag==42,"native completion reveals prepared main");
  Assert(fabs(login.progressBarFill.frame.size.width-230)<.01,"bar finishes at100");
  printf("R19_LOADING_PASS exact_extra_seconds=5 original_overlay_and_fill=1 auth_errors_unchanged=1 preparation_during_wait=1 no_early_reveal=1 unrelated_animations_unchanged=1 duplicate_transition_guard=1 elapsed=%.3f\n",CACurrentMediaTime()-started);fflush(stdout);exit(0);
 });return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(FixtureDelegate.class));}}
