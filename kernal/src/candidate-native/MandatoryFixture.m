#define KI_INTEGRITY_FIXTURE 1
// The regression suite exercises the enforced path; shipping builds run with
// the default 0 from KernalRelease.h.
#define KERNAL_INTEGRITY_ENFORCED 1
#define KU_MANDATORY_FIXTURE 1
#import "KernalRoutesR52.m"
#import "KernalMandatoryUpdateR52.m"
#import <objc/runtime.h>
#import <math.h>
static NSInteger SecurityReports;
static NSInteger Requests,Tickets,Opens,Prepares,UnderlyingTaps,LoginInstances,RootAssignments,UpdaterRootAssignments,KeyboardShows,UpdaterPresentations;
static NSInteger ServerRevision=33,ServerMinimum=32,ServerSequence=1;
static BOOL FailNetwork,PrepareReady=YES;
static NSTimeInterval PolicyReplyDelay=0;
static UIWindow *AppWindow;
static void(*OriginalPresentation)(id,SEL,UIViewController *,BOOL,void(^)(void));
static UITextField *LoginField;
static NSMutableArray *Cases;
static id(*OriginalSessionFactory)(id,SEL,NSURLSessionConfiguration *,id,NSOperationQueue *);
static void(*OriginalRootSetter)(id,SEL,UIViewController *);
static void Check(BOOL ok,NSString *message){if(!ok){fprintf(stderr,"MANDATORY_FAIL %s\n",message.UTF8String);exit(1);}}
static void Later(double seconds,void(^block)(void)){dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(seconds*NSEC_PER_SEC)),dispatch_get_main_queue(),block);}
static void Pass(NSString *name){[Cases addObject:name];}
__attribute__((visibility("default")))void KernalPrepareForAppUpdate(void(^completion)(BOOL,NSString *)){Prepares++;completion(PrepareReady,PrepareReady?@"ready":@"busy");}
static NSDictionary *Envelope(NSDictionary *body){
    NSData *raw=[NSJSONSerialization dataWithJSONObject:body options:0 error:nil];NSString *payload=[raw base64EncodedStringWithOptions:0];payload=[[[payload stringByReplacingOccurrencesOfString:@"+"withString:@"-"]stringByReplacingOccurrencesOfString:@"/"withString:@"_"]stringByReplacingOccurrencesOfString:@"="withString:@""];
    NSDictionary *fixture=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"fixture-signing-key"withExtension:@"json"]]options:0 error:nil];
    NSData *privateBytes=[[NSData alloc]initWithBase64EncodedString:fixture[@"private_key"] options:0];
    NSDictionary *attrs=@{(__bridge id)kSecAttrKeyType:(__bridge id)kSecAttrKeyTypeECSECPrimeRandom,(__bridge id)kSecAttrKeyClass:(__bridge id)kSecAttrKeyClassPrivate,(__bridge id)kSecAttrKeySizeInBits:@256};
    SecKeyRef signer=SecKeyCreateWithData((__bridge CFDataRef)privateBytes,(__bridge CFDictionaryRef)attrs,NULL);Check(signer!=NULL,@"fixture signing key");
    CFDataRef der=SecKeyCreateSignature(signer,kSecKeyAlgorithmECDSASignatureMessageX962SHA256,(__bridge CFDataRef)[payload dataUsingEncoding:NSUTF8StringEncoding],NULL);CFRelease(signer);Check(der!=NULL,@"fixture signature");
    NSString *signature=[(__bridge NSData *)der base64EncodedStringWithOptions:0];CFRelease(der);signature=[[[signature stringByReplacingOccurrencesOfString:@"+"withString:@"-"]stringByReplacingOccurrencesOfString:@"/"withString:@"_"]stringByReplacingOccurrencesOfString:@"="withString:@""];
    return @{@"payload":payload,@"signature":signature,@"signature_algorithm":@"ECDSA_P256_SHA256_DER",@"kid":fixture[@"kid"]};
}
@interface KUFixtureProtocol:NSURLProtocol @end
@implementation KUFixtureProtocol
+(BOOL)canInitWithRequest:(NSURLRequest *)request{return YES;}
+(NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request{return request;}
-(void)startLoading{Later(PolicyReplyDelay,^{[self finishLoading];});}
-(void)finishLoading{
    Check([self.request.URL.host isEqual:@"kernal-app-updates.breiner14ramirez.workers.dev"],@"unexpected real host");
    if(FailNetwork){[self.client URLProtocol:self didFailWithError:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorNotConnectedToInternet userInfo:nil]];return;}
    NSData *input=self.request.HTTPBody;
    if(!input&&self.request.HTTPBodyStream){NSMutableData *stream=NSMutableData.new;NSInputStream *s=self.request.HTTPBodyStream;[s open];uint8_t bytes[1024];NSInteger count;while((count=[s read:bytes maxLength:1024])>0)[stream appendBytes:bytes length:count];[s close];input=stream;}
    NSDictionary *body=input?[NSJSONSerialization JSONObjectWithData:input options:0 error:nil]:nil;
    if([self.request.URL.path isEqual:@"/v1/security/report"]){
      SecurityReports++;Check(body.count==4&&[body[@"client"]isEqual:@267]&&[body[@"reason"]isEqual:@"INTEGRITY_FAILURE"],@"minimal advisory report");
      NSData *data=[NSJSONSerialization dataWithJSONObject:@{@"ok":@YES,@"received":@YES,@"event_id":body[@"event_id"]}options:0 error:nil];
      [self.client URLProtocol:self didReceiveResponse:[[NSHTTPURLResponse alloc]initWithURL:self.request.URL statusCode:200 HTTPVersion:@"HTTP/1.1"headerFields:@{}]cacheStoragePolicy:NSURLCacheStorageNotAllowed];[self.client URLProtocol:self didLoadData:data];[self.client URLProtocolDidFinishLoading:self];return;
    }
    Requests++;Check(body&&body[@"nonce"],@"JSON request body");
    NSString *expected=[@"Bearer "stringByAppendingString:[@"a"stringByPaddingToLength:43 withString:@"a"startingAtIndex:0]];Check([[self.request valueForHTTPHeaderField:@"Authorization"]isEqual:expected],@"per-client authentication");
    NSMutableDictionary *response=[@{@"schema":@1,@"kind":@"policy",@"client":@267,@"current_revision":body[@"current_revision"],@"request_nonce":body[@"nonce"],@"policy_seq":@(ServerSequence),@"issued_at":@((NSInteger)NSDate.date.timeIntervalSince1970),@"bundle_id":NSBundle.mainBundle.bundleIdentifier,@"latest_revision":@(ServerRevision),@"min_revision":@(ServerMinimum),@"release_id":[NSString stringWithFormat:@"r%ld",(long)ServerRevision],@"version_label":[NSString stringWithFormat:@"R%ld",(long)ServerRevision],@"sha256":[@"b"stringByPaddingToLength:64 withString:@"b"startingAtIndex:0],@"mandatory":@([body[@"current_revision"]integerValue]<ServerMinimum)}mutableCopy];
    response[@"mandatory"]=@((BOOL)([body[@"current_revision"]integerValue]<ServerMinimum));
    if([self.request.URL.path isEqual:@"/v1/ticket"]){Tickets++;response[@"kind"]=@"ticket";response[@"manifest_url"]=[@"https://kernal-app-updates.breiner14ramirez.workers.dev/m/"stringByAppendingString:[@"A"stringByPaddingToLength:43 withString:@"A"startingAtIndex:0]];response[@"expires_at"]=@((NSInteger)NSDate.date.timeIntervalSince1970+60);}
    NSData *data=[NSJSONSerialization dataWithJSONObject:Envelope(response)options:0 error:nil];NSHTTPURLResponse *http=[[NSHTTPURLResponse alloc]initWithURL:self.request.URL statusCode:200 HTTPVersion:@"HTTP/1.1"headerFields:@{@"Content-Type":@"application/json"}];
    [self.client URLProtocol:self didReceiveResponse:http cacheStoragePolicy:NSURLCacheStorageNotAllowed];[self.client URLProtocol:self didLoadData:data];[self.client URLProtocolDidFinishLoading:self];
}
-(void)stopLoading{}
@end
static id MockSession(id cls,SEL cmd,NSURLSessionConfiguration *config,id delegate,NSOperationQueue *queue){config.protocolClasses=@[KUFixtureProtocol.class];return OriginalSessionFactory(cls,cmd,config,delegate,queue);}
static void MockOpen(id app,SEL cmd,NSURL *url,NSDictionary *options,void(^completion)(BOOL)){
    Check([url.scheme isEqual:@"itms-services"],@"only system installer opens");NSURLComponents *c=[NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];Check(c.queryItems.count==2,@"installer URL arguments");Opens++;if(completion)completion(YES);
}

@interface HostLoginController:UIViewController @end
@implementation HostLoginController
-(instancetype)init{if((self=[super init]))LoginInstances++;return self;}
-(void)viewDidLoad{[super viewDidLoad];self.view.backgroundColor=UIColor.blackColor;
 LoginField=[[UITextField alloc]initWithFrame:CGRectMake(24,210,310,56)];LoginField.placeholder=@"Email or Key Number";LoginField.backgroundColor=UIColor.darkGrayColor;LoginField.textColor=UIColor.whiteColor;LoginField.keyboardType=UIKeyboardTypeASCIICapable;LoginField.autocorrectionType=UITextAutocorrectionTypeNo;[self.view addSubview:LoginField];
 UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];button.frame=CGRectMake(24,300,310,56);[button setTitle:@"Fixture login" forState:UIControlStateNormal];[self.view addSubview:button];
}
@end
// Reproduce the host's rewriting of roots of extra windows. No updater should
// create a window or assign a root at all with the corrected modal path.
static void HostRootSetter(id window,SEL selector,UIViewController *controller){RootAssignments++;if([controller isKindOfClass:KUUpdatePoster.class])UpdaterRootAssignments++;OriginalRootSetter(window,selector,[controller isKindOfClass:KUUpdatePoster.class]?HostLoginController.new:controller);}
static void HostPresentation(id host,SEL selector,UIViewController *controller,BOOL animated,void(^completion)(void)){
 // Adversarial host: reject updater controller presentations. The new updater
 // must never call this path, even at cold start or after root changes.
 if([NSStringFromClass(controller.class)containsString:@"KUUpdatePoster"]){UpdaterPresentations++;return;}
 OriginalPresentation(host,selector,controller,animated,completion);
}
static KUUpdatePoster *Poster(void){KUUpdatePoster *p=[KUMandatoryUpdate.shared.posters objectForKey:AppWindow];return p.superview==AppWindow&&!p.hidden&&p.alpha>.9?p:nil;}
static void Finish(void){NSDictionary *report=@{@"status":@"PASS",@"count":@(Cases.count),@"cases":Cases,@"mock_http_requests":@(Requests),@"mock_install_tickets":@(Tickets),@"mock_installer_opens":@(Opens),@"keyboard_show_notifications":@(KeyboardShows),@"host_login_instances":@(LoginInstances),@"root_assignments":@(RootAssignments),@"updater_controller_presentations":@(UpdaterPresentations),@"real_network_or_game_calls":@0,@"physical_iphone_test":@NO};NSData *data=[NSJSONSerialization dataWithJSONObject:report options:NSJSONWritingPrettyPrinted error:nil];[data writeToFile:[NSHomeDirectory()stringByAppendingPathComponent:@"Documents/mandatory-results.json"]atomically:YES];printf("R50_MANDATORY_PASS %s\n",[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding].UTF8String);fflush(stdout);exit(0);}
static void CheckInput(NSString *phase,void(^done)(void)){
 Check(AppWindow.isKeyWindow&&[AppWindow.rootViewController isKindOfClass:HostLoginController.class]&&!AppWindow.rootViewController.presentedViewController,@"real login remains on original key window");
 CGPoint point=[LoginField convertPoint:CGPointMake(LoginField.bounds.size.width/2,LoginField.bounds.size.height/2)toView:AppWindow];UIView *hit=[AppWindow hitTest:point withEvent:nil];Check(hit==LoginField||[hit isDescendantOfView:LoginField],@"login field receives actual hit test");
 Check([LoginField becomeFirstResponder]&&LoginField.isFirstResponder&&LoginField.window.isKeyWindow,@"editable login owns keyboard-capable key window");
 LoginField.text=@"";[LoginField insertText:@"FIXTURE-TYPED-"];Check([LoginField.text isEqual:@"FIXTURE-TYPED-"],@"typing works");
 Check([LoginField respondsToSelector:@selector(pasteItemProviders:)],@"native paste support");
 [LoginField pasteItemProviders:@[[[NSItemProvider alloc]initWithObject:@"FIXTURE-PASTED"]]];
 Later(.7,^{Check([LoginField.text containsString:@"FIXTURE-PASTED"],@"paste through item provider works without reading real clipboard");Pass([phase stringByAppendingString:@": hit-test, first responder, typing and paste work"]);done();});
}
static void TestIntegrity(void){
 KUMandatoryUpdate *m=KUMandatoryUpdate.shared;KIFixtureVerificationDelay=0;PolicyReplyDelay=0;NSInteger before=Requests;KIFixtureValid=NO;[m verifyIntegrity];
 Later(.4,^{Check(KernalAppUpdateAccessBlocked()&&Poster()&&!m.integrityValid,@"invalid bundle visibly blocks");Pass(@"tamper failure shows visible non-dismissable poster without closing app");
 [m check];[Poster().update sendActionsForControlEvents:UIControlEventTouchUpInside];
 Later(.4,^{Check(Requests==before&&Opens==1&&SecurityReports==1,@"tamper failure only sends one advisory report and cannot use update policy or installer");Pass(@"invalid integrity does not open a changed update origin");
 KIFixtureValid=YES;[m verifyIntegrity];Later(.5,^{Check(!KernalAppUpdateAccessBlocked()&&!Poster(),@"repaired bundle restores normal login");Pass(@"successful revalidation removes security view without replacing login");CheckInput(@"after integrity check",^{Finish();});});});});
}
static void TestUpdated(void){KUMandatoryUpdate *m=KUMandatoryUpdate.shared;NSMutableDictionary *cfg=m.store.config.mutableCopy;cfg[@"revision"]=@33;m.store=[[KUPolicyStore alloc]initWithConfig:cfg path:m.store.cachePath];[m render];[m check];
 Later(.7,^{Check(!KernalAppUpdateAccessBlocked()&&!Poster(),@"new version releases modal");Pass(@"new required version dismisses only the updater modal");CheckInput(@"after update",^{
  KIFixtureVerificationDelay=.45;PolicyReplyDelay=.25;
  for(int i=0;i<3;i++)[NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:UIApplication.sharedApplication];
  Later(.15,^{Check(!KernalAppUpdateAccessBlocked()&&!Poster()&&KUMandatoryUpdate.shared.pendingShields.count==0&&LoginField.isFirstResponder,@"delayed foreground recheck never blocks valid UI or steals focus");Pass(@"foreground revalidation is invisible while trusted current state remains valid");});
  Later(.8,^{Check(!KernalAppUpdateAccessBlocked()&&!Poster()&&LoginField.isFirstResponder,@"foreground rechecks do not steal the keyboard");Pass(@"foreground rechecks preserve login focus and editable state");Check(LoginInstances==1&&UpdaterRootAssignments==0&&UpdaterPresentations==0,@"no auxiliary login or root replacement");Pass(@"no auxiliary window, duplicate login, controller presentation or root assignment");TestIntegrity();});
 });});
}
static void TestInstall(void){KUMandatoryUpdate *m=KUMandatoryUpdate.shared;FailNetwork=NO;PrepareReady=YES;KUUpdatePoster *p=Poster();
 CGPoint center=[p.update convertPoint:CGPointMake(p.update.bounds.size.width/2,p.update.bounds.size.height/2)toView:AppWindow];UIView *hit=[AppWindow hitTest:center withEvent:nil];Check(hit==p.update||[hit isDescendantOfView:p.update],@"Actualizar button receives actual screen hit test");Pass(@"actual update button is visible and receives touches");
 [p.update sendActionsForControlEvents:UIControlEventTouchUpInside];[p.update sendActionsForControlEvents:UIControlEventTouchUpInside];
 Later(.8,^{Check(Tickets==1&&Opens==1&&Poster()&&KernalAppUpdateAccessBlocked(),@"single installer request and no unlock on return");Pass(@"one touch path opens one installer; cancel leaves modal required");m.store=[[KUPolicyStore alloc]initWithConfig:m.store.config path:m.store.cachePath];FailNetwork=YES;[m check];
 Later(.5,^{Check(Poster()&&KernalAppUpdateAccessBlocked(),@"offline mandatory remains visible");Pass(@"offline mandatory cache retains visible poster");FailNetwork=NO;TestUpdated();});});
}
static void TestRequired(void){KUMandatoryUpdate *m=KUMandatoryUpdate.shared;KUUpdatePoster *p=Poster();Check(p&&KernalAppUpdateAccessBlocked()&&AppWindow.isKeyWindow,@"mandatory modal on existing real window");Pass(@"mandatory poster covers original login without another window or controller");Check(isfinite((float)p.layer.zPosition)&&p.layer.zPosition<1000000,@"poster depth remains finite in renderer float precision");Pass(@"poster depth is safe for device renderer precision");
 Check(![p isKindOfClass:UIViewController.class]&&p.accessibilityViewIsModal&&![p accessibilityPerformEscape],@"no modal dismissal");Pass(@"modal cannot be dismissed by escape or swipe");
 Check(LoginField.window==AppWindow&&!LoginField.isFirstResponder,@"keyboard dismissed only for visible update");Pass(@"underlying login keyboard is resigned only while poster is visible");
 CGPoint fieldPoint=[LoginField convertPoint:CGPointMake(20,20)toView:AppWindow];UIView *hit=[AppWindow hitTest:fieldPoint withEvent:nil];Check(hit!=LoginField&&![hit isDescendantOfView:LoginField],@"modal blocks real underlying touches");Pass(@"underlying login receives no touches while update is required");
 UIGraphicsBeginImageContextWithOptions(AppWindow.bounds.size,YES,2);[AppWindow drawViewHierarchyInRect:AppWindow.bounds afterScreenUpdates:YES];UIImage *shot=UIGraphicsGetImageFromCurrentImageContext();UIGraphicsEndImageContext();[UIImagePNGRepresentation(shot)writeToFile:[NSHomeDirectory()stringByAppendingPathComponent:@"Documents/r46-mandatory-fixture.png"]atomically:YES];
 UIViewController *login=AppWindow.rootViewController;AppWindow.rootViewController=UIViewController.new;
 Later(.6,^{Check(Poster()&&KernalAppUpdateAccessBlocked(),@"poster follows host root replacement");Pass(@"required view survives host screen replacement");AppWindow.rootViewController=login;
 Later(.6,^{Check(Poster(),@"poster returns to original login after host transition");Pass(@"required poster returns to original login after host transition");UIWindow *elevated=[[UIWindow alloc]initWithFrame:AppWindow.bounds];elevated.rootViewController=UIViewController.new;elevated.windowLevel=UIWindowLevelAlert+1;[elevated makeKeyAndVisible];
 [m render];KUUpdatePoster *front=[m.posters objectForKey:elevated];Check(front.superview==elevated&&front.update.enabled,@"elevated app window has visible usable poster");
 CGPoint fp=[front.update convertPoint:CGPointMake(front.update.bounds.size.width/2,front.update.bounds.size.height/2)toView:elevated];UIView *fh=[elevated hitTest:fp withEvent:nil];Check(fh==front.update||[fh isDescendantOfView:front.update],@"elevated window button actual hit test");Pass(@"poster and button work on elevated application windows");
 elevated.hidden=YES;[AppWindow makeKeyAndVisible];[m render];Check(![m.posters objectForKey:elevated],@"hidden window poster removed");Pass(@"hidden application window releases only its own poster");
 KUUpdatePoster *saved=Poster();[saved removeFromSuperview];UIView *cover=[[UIView alloc]initWithFrame:AppWindow.bounds];[AppWindow addSubview:cover];
 [m render];Check(Poster()==saved&&AppWindow.subviews.lastObject==saved,@"removed poster reattaches above host replacement content");[cover removeFromSuperview];Pass(@"removed or obscured poster reattaches above host content");
 Check(UpdaterPresentations==0,@"updater avoids intercepted controller presentation");Pass(@"host controller presentation interception cannot hide updater");
 PrepareReady=NO;[Poster().update sendActionsForControlEvents:UIControlEventTouchUpInside];Later(.3,^{Check(!m.busy&&!Tickets&&Poster(),@"unsafe operation cannot open installer");Pass(@"in-progress action blocks installer without hiding poster");[Poster()removeFromSuperview];Later(.45,^{Check(Poster(),@"visibility watchdog restores removed poster without explicit render");Pass(@"automatic visibility watchdog restores host-removed poster");TestInstall();});});});});
}
static void TestInitial(void){Check(!KernalAppUpdateAccessBlocked()&&!Poster(),@"current release permits login");CheckInput(@"initial current version",^{ServerMinimum=33;ServerSequence=2;[KUMandatoryUpdate.shared check];Later(.7,^{TestRequired();});});}
@interface MandatoryDelegate:UIResponder<UIApplicationDelegate>@end
@implementation MandatoryDelegate
-(BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options{
 Cases=NSMutableArray.new;[NSNotificationCenter.defaultCenter addObserverForName:UIKeyboardDidShowNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note){KeyboardShows++;}];NSString *reportCache=[NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,NSUserDomainMask,YES).firstObject stringByAppendingPathComponent:@"KERNAL/SecurityReport-v1.dat"];[NSFileManager.defaultManager removeItemAtPath:reportCache error:nil];NSString *cache=[NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,NSUserDomainMask,YES).firstObject stringByAppendingPathComponent:@"KERNAL/UpdatePolicy-v1.dat"];[NSFileManager.defaultManager removeItemAtPath:cache error:nil];
 OriginalPresentation=(void *)method_setImplementation(class_getInstanceMethod(UIViewController.class,@selector(presentViewController:animated:completion:)),(IMP)HostPresentation);
 OriginalRootSetter=(void *)method_setImplementation(class_getInstanceMethod(UIWindow.class,@selector(setRootViewController:)),(IMP)HostRootSetter);
 AppWindow=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];AppWindow.rootViewController=HostLoginController.new;[AppWindow makeKeyAndVisible];
 OriginalSessionFactory=(void *)method_setImplementation(class_getClassMethod(NSURLSession.class,@selector(sessionWithConfiguration:delegate:delegateQueue:)),(IMP)MockSession);method_setImplementation(class_getInstanceMethod(UIApplication.class,@selector(openURL:options:completionHandler:)),(IMP)MockOpen);
 KIFixtureVerificationDelay=.7;PolicyReplyDelay=.6;
 [KUMandatoryUpdate.shared start];
 Later(.25,^{KUMandatoryUpdate *m=KUMandatoryUpdate.shared;[m render];Check(KernalAppUpdateAccessBlocked()&&!Poster()&&!m.integrityChecked,@"initial integrity is silent and fail closed");Check(m.pendingShields.count==1,@"pending check uses one clear shield on the original window");CGPoint pt=[LoginField convertPoint:CGPointMake(20,20)toView:AppWindow];Check([[AppWindow hitTest:pt withEvent:nil]isKindOfClass:KUSilentVerificationShield.class],@"pending verification cannot reach underlying controls");Pass(@"cold integrity check has no installation/update poster and no fail-open input");});
 Later(.9,^{KUMandatoryUpdate *m=KUMandatoryUpdate.shared;Check(m.integrityChecked&&m.integrityValid&&m.checking&&KernalAppUpdateAccessBlocked()&&!Poster(),@"initial policy wait is also silent and fail closed");Pass(@"normal initial network wait never flashes the update poster");});
 Later(1.8,^{KIFixtureVerificationDelay=0;PolicyReplyDelay=0;Check(KUMandatoryUpdate.shared.pendingShields.count==0,@"temporary shields are fully removed");Pass(@"successful checks remove every temporary input shield");TestInitial();});return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(MandatoryDelegate.class));}}
