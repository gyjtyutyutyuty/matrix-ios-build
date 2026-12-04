#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
static NSString *KCEnteredLicense=@"fixture-only",*KDProfileUID,*KDProfileName,*KDProfileRegion;
static NSDictionary *KDProfileStats,*KDProfileImages;
static BOOL KCValidUID(NSString *s){return s.length>0;}
static NSString *KCFingerprint(void){return @"00000000-0000-0000-0000-000000000001";}
BOOL KernalAppUpdateAccessBlocked(void){return NO;}
#import "KernalRecargasR29.m"
#import "KernalIOSTabR58.m"
static void FixtureNoNetworkStart(id value,SEL selector){((KARecharge*)value).loading=NO;}
static int checks=0,selectCalls=0,presentCalls=0,legacySelectedCalls=0;
static void check(BOOL condition,NSString *message){checks++;if(!condition){fprintf(stderr,"NAV_FAIL %s\n",message.UTF8String);exit(2);}}
@interface FFAssets34Stage5Navigation:UIView
-(void)ffStage2Select:(UIButton*)sender;
@end
@implementation FFAssets34Stage5Navigation
-(void)ffStage2Select:(UIButton*)sender{selectCalls++;for(UIButton*b in self.subviews)if([b isKindOfClass:UIButton.class])b.selected=(b==sender);}
@end
@interface MainViewController:UIViewController @end
@implementation MainViewController @end
@interface KernalIOSCenterController:UIViewController
-(void)closeCenter;
@end
@interface KernalCompatRuntime:NSObject
@property(nonatomic,strong)UINavigationController *iosCenterNavigation;
@property(nonatomic,weak)UIViewController *iosController;
@property(nonatomic,strong)UILabel *iosTabLabel;
+(instancetype)shared;
-(void)presentIOSCenter;-(void)dismissIOSCenter;-(void)handleIOSButton:(id)sender;-(void)handleIOSTabGesture:(id)sender;-(void)setIOSTabSelected:(BOOL)selected;
@end
@implementation KernalIOSCenterController
-(void)viewDidLoad{[super viewDidLoad];self.title=@"Centro iOS";self.view.backgroundColor=[UIColor colorWithWhite:.04 alpha:1];UILabel*l=[[UILabel alloc]initWithFrame:CGRectMake(20,100,300,80)];l.text=@"Centro iOS · Datos ficticios";l.textColor=UIColor.whiteColor;[self.view addSubview:l];self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc]initWithTitle:@"Atrás" style:UIBarButtonItemStylePlain target:self action:@selector(closeCenter)];}
-(void)closeCenter{[KernalCompatRuntime.shared dismissIOSCenter];}
@end
@implementation KernalCompatRuntime
+(instancetype)shared{static id value;static dispatch_once_t once;dispatch_once(&once,^{value=self.new;});return value;}
-(void)presentIOSCenter{
 presentCalls++;dispatch_async(dispatch_get_main_queue(),^{
  if(self.iosCenterNavigation.view.window){self.iosCenterNavigation.view.hidden=NO;return;}
  UINavigationController*nav=[[UINavigationController alloc]initWithRootViewController:KernalIOSCenterController.new];self.iosCenterNavigation=nav;
  [self.iosController addChildViewController:nav];nav.view.frame=CGRectMake(0,20,self.iosController.view.bounds.size.width,self.iosController.view.bounds.size.height-130);[self.iosController.view addSubview:nav.view];[nav didMoveToParentViewController:self.iosController];[self setIOSTabSelected:YES];
 });
}
-(void)dismissIOSCenter{dispatch_async(dispatch_get_main_queue(),^{UINavigationController*old=self.iosCenterNavigation;[old willMoveToParentViewController:nil];[old.view removeFromSuperview];[old removeFromParentViewController];self.iosCenterNavigation=nil;[self setIOSTabSelected:NO];});}
-(void)handleIOSButton:(id)sender{[self presentIOSCenter];}
-(void)handleIOSTabGesture:(id)sender{[self presentIOSCenter];}
-(void)setIOSTabSelected:(BOOL)selected{legacySelectedCalls++;FFAssets34Stage5Navigation*n=(id)[self.iosController.view viewWithTag:900];[(UIButton*)[n viewWithTag:KNIFirst]setSelected:!selected];[(UIButton*)[n viewWithTag:KNIIOSTag]setSelected:selected];}
@end
@interface Delegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow*window;
@property(nonatomic,strong)MainViewController*host;
@property(nonatomic,strong)FFAssets34Stage5Navigation*navigation;
@end
@implementation Delegate
-(UIButton*)button:(NSInteger)tag{return(id)[self.navigation viewWithTag:tag];}
-(void)tap:(NSInteger)tag{[self.navigation ffStage2Select:[self button:tag]];if(tag==KNIIOSTag)[KernalCompatRuntime.shared handleIOSButton:[self button:tag]];}
-(void)later:(dispatch_block_t)body{dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC/10),dispatch_get_main_queue(),body);}
-(void)assertTab:(NSInteger)tag{
 for(NSInteger t=KNIFirst;t<=KNILast;t++)check([self button:t].selected==(t==tag),@"exactly the visible tab is selected");
 BOOL center=KernalCompatRuntime.shared.iosCenterNavigation.viewIfLoaded.superview!=nil;check(center==(tag==KNIIOSTag),@"center never covers another tab");
 KARecharge*c=objc_getAssociatedObject(self.host.view,KAKey);check(c.active==(tag==KNIFirst+3),@"recharge lifecycle and navigation hooks compose");check(tag==KNIFirst+3||!c.panel||c.panel.hidden,@"recharge hidden outside its tab");
 check(self.window.rootViewController==self.host,@"root controller preserved");
}
-(void)cycle:(NSUInteger)index{
 NSArray*targets=@[@(KNIFirst),@(KNIFirst+2),@(KNIFirst+3),@(KNIFirst+4)];
 if(index==targets.count){[self rapidTests];return;}
 [self tap:KNIIOSTag];[self later:^{[self assertTab:KNIIOSTag];int before=selectCalls;[self tap:[targets[index]integerValue]];check(selectCalls==before+1,@"other tab original selection runs once");[self assertTab:[targets[index]integerValue]];[self cycle:index+1];}];
}
-(void)rapidTests{
 [self tap:KNIIOSTag];[self tap:KNIFirst+2];[self later:^{[self assertTab:KNIFirst+2];
  [self tap:KNIIOSTag];[self tap:KNIFirst+4];[self tap:KNIIOSTag];[self later:^{[self assertTab:KNIIOSTag];
   UINavigationController*nav=KernalCompatRuntime.shared.iosCenterNavigation;UIViewController*center=nav.viewControllers.firstObject;
   [center viewWillAppear:NO];check([nav.navigationBar.standardAppearance.titleTextAttributes[NSForegroundColorAttributeName]isEqual:UIColor.whiteColor],@"dark navigation title is readable");
   ((void(*)(id,SEL))objc_msgSend)(center,@selector(closeCenter));[self assertTab:KNIFirst];
   [self tap:KNIIOSTag];[self later:^{[self assertTab:KNIIOSTag];[KernalCompatRuntime.shared dismissIOSCenter];[self.navigation ffStage2Select:[self button:KNIFirst+3]];[self later:^{[self assertTab:KNIFirst+3];[self finish];}];}];
  }];
 }];
}
-(void)finish{
 UIViewController*foreign=UIViewController.new;[self.host addChildViewController:foreign];[self.host.view addSubview:foreign.view];[foreign didMoveToParentViewController:self.host];
 UINavigationController*fake=[[UINavigationController alloc]initWithRootViewController:UIViewController.new];KernalCompatRuntime.shared.iosCenterNavigation=fake;
 [self.navigation ffStage2Select:[self button:KNIFirst]];check(foreign.parentViewController==self.host&&foreign.view.superview==self.host.view,@"unrelated child remains untouched");KernalCompatRuntime.shared.iosCenterNavigation=nil;
 for(NSNumber*width in @[@320,@390,@430]){self.navigation.frame=CGRectMake(0,0,width.doubleValue,90);for(NSInteger t=KNIFirst;t<=KNILast;t++){UIButton*b=[self button:t];b.frame=CGRectMake((t-KNIFirst)*width.doubleValue/5,0,width.doubleValue/5,80);}KNIInstall(self.host,self.navigation);check([[[self button:KNIIOSTag]titleForState:UIControlStateNormal]isEqual:@"iOS"],@"iOS label stable after repeated layout");}
 printf("NAVIGATION_R58_PASS checks=%d selections=%d original_presentations=%d rapid_switch=1 back_arrow=1 foreign_controller_preserved=1 root_preserved=1 label_ios=1 title_contrast=1 widths=3 provider_requests=0 game_writes=0\n",checks,selectCalls,presentCalls);fflush(stdout);exit(0);
}
-(BOOL)application:(UIApplication*)app didFinishLaunchingWithOptions:(NSDictionary*)options{
 self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];self.host=MainViewController.new;self.host.view.backgroundColor=UIColor.blackColor;self.window.rootViewController=self.host;[self.window makeKeyAndVisible];
 UIView*anchor=[[UIView alloc]initWithFrame:CGRectMake(0,20,self.host.view.bounds.size.width,self.host.view.bounds.size.height-130)];anchor.tag=0x46535001;[self.host.view addSubview:anchor];
 self.navigation=[[FFAssets34Stage5Navigation alloc]initWithFrame:CGRectMake(0,self.host.view.bounds.size.height-100,self.host.view.bounds.size.width,90)];self.navigation.tag=900;[self.host.view addSubview:self.navigation];
 for(NSInteger t=KNIFirst;t<=KNILast;t++){UIButton*b=[UIButton buttonWithType:UIButtonTypeSystem];b.tag=t;[b setTitle:t==KNIIOSTag?@"Spotify":@"Tab" forState:0];b.selected=t==KNIFirst;[self.navigation addSubview:b];}
 KernalCompatRuntime.shared.iosController=self.host;KernalCompatRuntime.shared.iosTabLabel=UILabel.new;
 method_setImplementation(class_getInstanceMethod(KARecharge.class,@selector(start)),(IMP)FixtureNoNetworkStart);KAInstall(self.host,self.navigation);
 [self later:^{
 #ifdef KNI_BASELINE
  [self tap:KNIIOSTag];[self later:^{[self tap:KNIFirst+2];check(KernalCompatRuntime.shared.iosCenterNavigation.viewIfLoaded.superview==self.host.view,@"baseline reproduces overlap");puts("NAVIGATION_BASELINE_REPRODUCED overlay_remains_on_estado=1");fflush(stdout);exit(0);}];
 #else
  KNIInstall(self.host,self.navigation);KNIInstall(self.host,self.navigation);check([[[self button:KNIIOSTag]titleForState:0]isEqual:@"iOS"],@"Spotify renamed");[self cycle:0];
 #endif
 }];return YES;
}
@end
int main(int argc,char**argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(Delegate.class));}}
