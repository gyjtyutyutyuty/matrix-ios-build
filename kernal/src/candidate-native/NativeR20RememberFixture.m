#include <unistd.h>
#import "KernalRememberR20.m"

static int loginCalls,successCalls;
static void Assert(BOOL value,const char *why){if(!value){fprintf(stderr,"R20_FAIL %s\n",why);exit(1);}}
@interface LoginViewController:UIViewController
@property(nonatomic,strong)UITextField *keyField;
@property(nonatomic,strong)id displayLink;
@property(nonatomic)BOOL serverFinished,serverSuccess,transitionTriggered;
- (void)handleLogin;
- (void)executeSuccessTransition;
@end
@implementation LoginViewController
- (void)viewDidLoad {[super viewDidLoad];self.keyField=UITextField.new;[self.view addSubview:self.keyField];}
- (void)handleLogin {loginCalls++;self.serverFinished=NO;self.serverSuccess=NO;self.transitionTriggered=NO;}
- (void)executeSuccessTransition {successCalls++;if(self.serverFinished&&self.serverSuccess&&!self.transitionTriggered)self.transitionTriggered=YES;}
@end
@interface FixtureDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow *window;
@end
@implementation FixtureDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
 KRInstall();
 NSArray *args=NSProcessInfo.processInfo.arguments;
 NSString *mode=args.lastObject;
 if([mode isEqual:@"seed"]){SecItemDelete((__bridge CFDictionaryRef)KRQuery());}
 self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];LoginViewController *login=LoginViewController.new;
 self.window.rootViewController=login;[self.window makeKeyAndVisible];
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.3*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
  if([mode isEqual:@"seed"]){
   Assert(!KRRead()&&loginCalls==0,"empty store never auto submits");
   Assert(!KRNormalized(@"")&&!KRNormalized(@"a\nb")&&!KRNormalized(@42),"invalid input bounded");
   login.keyField.text=@"  FIXTURE-ACCEPTED-R20  ";[login handleLogin];
   Assert(!KRRead()&&loginCalls==1,"not saved when submitted");
   [login executeSuccessTransition];Assert(!KRRead(),"pending not saved");
   login.serverFinished=YES;[login executeSuccessTransition];Assert(!KRRead(),"rejected not saved");
   login.serverSuccess=YES;[login executeSuccessTransition];
   Assert([KRRead() isEqual:@"FIXTURE-ACCEPTED-R20"],"accepted saved normalized");
   NSMutableDictionary *q=KRQuery().mutableCopy;q[(__bridge id)kSecReturnAttributes]=@YES;CFTypeRef attrs=NULL;
   Assert(SecItemCopyMatching((__bridge CFDictionaryRef)q,&attrs)==errSecSuccess,"read storage attributes");
   NSDictionary *a=CFBridgingRelease(attrs);
   Assert([a[(__bridge id)kSecAttrAccessible] isEqual:(__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly]&&! [a[(__bridge id)kSecAttrSynchronizable] boolValue],"device only unlocked no sync");
   Assert(![NSUserDefaults.standardUserDefaults objectForKey:@"last-accepted-license"],"not in defaults");
   printf("R20_SEED_PASS accepted_only=1 keychain_device_only=1 no_plaintext_defaults=1 pid=%d\n",getpid());
  }else if([mode isEqual:@"read"]){
   Assert(loginCalls==1&&[login.keyField.text isEqual:@"FIXTURE-ACCEPTED-R20"],"cold auto entry invoked normal login");
   Assert(!login.serverFinished&&!login.serverSuccess&&!login.transitionTriggered,"auto entry does not grant access");
   [login viewDidAppear:NO];[login viewDidAppear:YES];Assert(loginCalls==1,"no repeated appearance request");
   login.serverFinished=YES;login.serverSuccess=NO;[login executeSuccessTransition];
   Assert(!login.transitionTriggered,"invalid saved key does not open app");
   [login viewDidAppear:NO];Assert(loginCalls==1,"failed auth not auto retried");
   login.keyField.text=@"FIXTURE-REPLACEMENT-R20";[login handleLogin];
   Assert([KRRead() isEqual:@"FIXTURE-ACCEPTED-R20"],"old key retained until new acceptance");
   login.serverFinished=YES;login.serverSuccess=YES;[login executeSuccessTransition];
   Assert([KRRead() isEqual:@"FIXTURE-REPLACEMENT-R20"],"manual replacement updates exact item");
   login.keyField.text=@"FIXTURE-LATE-R20";[login handleLogin];KRForget();
   login.serverFinished=YES;login.serverSuccess=YES;[login executeSuccessTransition];
   Assert(!KRRead(),"logout defeats late success write");
   KRAutomaticAttempted=NO;login.keyField.text=@"";login.transitionTriggered=NO;int count=loginCalls;
   [login viewDidAppear:NO];Assert(loginCalls==count,"logout suppresses this process");
   printf("R20_COLD_PASS normal_validation=1 no_auth_bypass=1 one_auto_attempt=1 manual_replace=1 logout=1 late_callback_blocked=1 pid=%d\n",getpid());
  }else{
   Assert([mode isEqual:@"empty"]&&!KRRead()&&loginCalls==0,"logout survives next process");
   // Saving a manual credential is allowed even after explicit logout.
   login.keyField.text=@"FIXTURE-MANUAL-R20";[login handleLogin];login.serverFinished=YES;login.serverSuccess=YES;[login executeSuccessTransition];
   Assert(KRRead()!=nil,"manual accepted key stored");KRForget();
   printf("R20_LOGOUT_PASS next_process_empty=1 manual_login_retained=1 pid=%d\n",getpid());
  }
  fflush(stdout);exit(0);
 });return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(FixtureDelegate.class));}}
