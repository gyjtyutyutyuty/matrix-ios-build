// UI navigation only. Does not enable Developer Mode, pair, mark steps complete or change access policy.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
extern BOOL KernalAppUpdateAccessBlocked(void);
static const void *KPSStateKey=&KPSStateKey,*KPSDecoratedKey=&KPSDecoratedKey;
static IMP KPSOriginalPIN,KPSOriginalPrepare,KPSOriginalSummary;
@interface KPSState:NSObject
@property(nonatomic,weak)UIViewController *host;
@property(nonatomic)BOOL attempted;
@property(nonatomic)NSUInteger generation;
@property(nonatomic)NSUInteger islandAttempts;
@property(nonatomic)BOOL islandClosed;
@property(nonatomic,copy)NSString *pairingSession;
@end
@implementation KPSState @end
static id KPSGet(id obj,NSString *name){SEL s=NSSelectorFromString(name);return[obj respondsToSelector:s]?((id(*)(id,SEL))objc_msgSend)(obj,s):nil;}
static id KPSRuntime(void){return KPSGet(NSClassFromString(@"KernalCompatRuntime"),@"shared");}
static BOOL KPSActive(void){
#ifdef KPS_TESTING
 extern BOOL KPSFixtureActive;return KPSFixtureActive;
#else
 return UIApplication.sharedApplication.applicationState==UIApplicationStateActive;
#endif
}
static BOOL KPSReady(id runtime,KPSState *state){
 if(!state||!KPSActive()||KernalAppUpdateAccessBlocked())return NO;
 UIViewController *host=state.host;UIView *view=host.viewIfLoaded;UIWindow *window=view.window;
 if(!window||window.hidden||view.hidden||view.alpha<=.01||window.alpha<=.01||host.isBeingDismissed)return NO;
 UIViewController *root=window.rootViewController;
 if(root!=host&&(![root isKindOfClass:UINavigationController.class]||![[((UINavigationController*)root) viewControllers]containsObject:host]))return NO;
 UINavigationController *nav=KPSGet(runtime,@"iosCenterNavigation");Class cls=NSClassFromString(@"KernalIOSCenterController");
 if(!cls||![nav isKindOfClass:UINavigationController.class]||![nav.viewControllers.firstObject isKindOfClass:cls]||nav.parentViewController!=host||nav.viewIfLoaded.superview!=view||nav.viewIfLoaded.window!=window||nav.view.hidden)return NO;
 UIButton *tab=(id)[view viewWithTag:0x46535011];return[tab isKindOfClass:UIButton.class]&&tab.selected;
}
static BOOL KPSPINValid(id pin){
 if(![pin isKindOfClass:NSString.class]||[pin length]<4||[pin length]>12)return NO;
 return[pin rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet].location==NSNotFound;
}
// This preference records guidance shown, NEVER pairing success or permission.
// It is scoped to the sealed installation identity, and contains no PIN or credential.
static NSUserDefaults *KPSGuidanceDefaults(void){
#ifdef KPS_TESTING
 extern NSUserDefaults *KPSFixtureDefaults;return KPSFixtureDefaults;
#else
 return NSUserDefaults.standardUserDefaults;
#endif
}
static NSString *KPSGuidanceKey(void){
#ifdef KPS_TESTING
 extern NSString *KPSFixtureBinding;NSString *binding=KPSFixtureBinding;
#else
 NSString *path=[NSBundle.mainBundle pathForResource:@"KernalUpdate" ofType:@"plist"];
 NSString *binding=[NSDictionary dictionaryWithContentsOfFile:path][@"recipientBinding"];
#endif
 if(![binding isKindOfClass:NSString.class]||binding.length!=64||[binding rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"].invertedSet].location!=NSNotFound)return nil;
 return[@"KernalPairingGuidance.ios27." stringByAppendingString:binding];
}
// All system presentation is optional; the original native PIN alert remains intact.
static id KPIManager(void){
 Class c=NSClassFromString(@"KernalPairingIslandManager");
#ifndef KPS_TESTING
 if(!c){NSBundle *b=[NSBundle bundleWithPath:[NSBundle.mainBundle.privateFrameworksPath stringByAppendingPathComponent:@"KernalPairingHost.framework"]];[b load];c=NSClassFromString(@"KernalPairingIslandManager");}
#endif
 SEL shared=NSSelectorFromString(@"sharedManager");return[c respondsToSelector:shared]?((id(*)(id,SEL))objc_msgSend)(c,shared):nil;
}
static void KPIEnd(KPSState *state){
 if(!state.pairingSession)return;id manager=KPIManager();SEL end=NSSelectorFromString(@"endSession:");
 if([manager respondsToSelector:end])((void(*)(id,SEL,id))objc_msgSend)(manager,end,state.pairingSession);
 state.pairingSession=nil;state.islandClosed=YES;
}
static void KPIBegin(KPSState *state,BOOL pinEvent){
 if(!state||state.pairingSession||state.islandClosed||!KPSActive()||KernalAppUpdateAccessBlocked())return;
 // One early attempt; if rejected, allow only one recovery at the actual PIN callback.
 if(state.islandAttempts>=(pinEvent?2:1))return;
 state.islandAttempts++;id manager=KPIManager();SEL start=NSSelectorFromString(@"beginSession:");
 NSString *session=NSUUID.UUID.UUIDString;
 if([manager respondsToSelector:start]&&((BOOL(*)(id,SEL,id))objc_msgSend)(manager,start,session))state.pairingSession=session;
}
static void KPIPIN(KPSState *state,id pin){
 if(!state.pairingSession||![pin isKindOfClass:NSString.class]||[pin length]!=6||!KPSPINValid(pin)||KernalAppUpdateAccessBlocked())return;
 id manager=KPIManager();SEL update=NSSelectorFromString(@"updatePIN:session:");
 if([manager respondsToSelector:update])((void(*)(id,SEL,id,id))objc_msgSend)(manager,update,pin,state.pairingSession);
}
static BOOL KPIAcceptURL(NSURL *url){
 // Consume our URL family even when expired/foreign. Never hand it to a file browser.
 if(![url isKindOfClass:NSURL.class]||![url.scheme isEqual:@"kernal-pairing"])return NO;
 id runtime=KPSRuntime();KPSState *state=objc_getAssociatedObject(runtime,KPSStateKey);id manager=KPIManager();SEL accept=NSSelectorFromString(@"acceptsURL:session:");
 if(!state.pairingSession||KernalAppUpdateAccessBlocked()||![manager respondsToSelector:accept]||!((BOOL(*)(id,SEL,id,id))objc_msgSend)(manager,accept,url,state.pairingSession))return YES;
 __weak KPSState *weak=state;NSString *session=state.pairingSession;
 dispatch_async(dispatch_get_main_queue(),^{
  KPSState *current=weak;if(!current||![current.pairingSession isEqual:session]||!KPSActive()||KernalAppUpdateAccessBlocked())return;
#ifndef KPS_TESTING
  KNIChooseIOS(KNIState(runtime));SEL open=NSSelectorFromString(@"presentIOSCenter");if([runtime respondsToSelector:open])((void(*)(id,SEL))objc_msgSend)(runtime,open);
#endif
  dispatch_async(dispatch_get_main_queue(),^{
   if(![current.pairingSession isEqual:session]||!KPSReady(runtime,current))return;
   SEL getter=NSSelectorFromString(@"currentPINForSession:");NSString *pin=[manager respondsToSelector:getter]?((id(*)(id,SEL,id))objc_msgSend)(manager,getter,session):nil;
   UIViewController *top=KPSGet(runtime,@"topController");if([top isKindOfClass:UIAlertController.class]||top.presentedViewController)return;
   SEL show=NSSelectorFromString(@"showPairingPIN:");if(KPSPINValid(pin)&&[runtime respondsToSelector:show])((void(*)(id,SEL,id))objc_msgSend)(runtime,show,pin);
  });
 });return YES;
}
static IMP KPIOriginalURL;
static BOOL KPIApplicationURL(id delegate,SEL selector,UIApplication *app,NSURL *url,NSDictionary *options){
 if(KPIAcceptURL(url))return YES;
 return KPIOriginalURL?((BOOL(*)(id,SEL,id,id,id))KPIOriginalURL)(delegate,selector,app,url,options):NO;
}
static void KPIInstallURL(void){
#ifndef KPS_TESTING
 static BOOL installed;if(installed)return;id delegate=UIApplication.sharedApplication.delegate;if(!delegate)return;
 Class cls=[delegate class];SEL selector=@selector(application:openURL:options:);Method m=class_getInstanceMethod(cls,selector);
 if(m){char t[8]={0};method_getReturnType(m,t,sizeof(t));if(method_getNumberOfArguments(m)!=5||(t[0]!='B'&&t[0]!='c'))return;
  KPIOriginalURL=method_getImplementation(m);if(!class_addMethod(cls,selector,(IMP)KPIApplicationURL,method_getTypeEncoding(m)))KPIOriginalURL=method_setImplementation(class_getInstanceMethod(cls,selector),(IMP)KPIApplicationURL);
 }else class_addMethod(cls,selector,(IMP)KPIApplicationURL,"B@:@@@");installed=YES;
#endif
}
static void KPSSystemOpen(NSURL *url,void(^done)(BOOL)){
 [UIApplication.sharedApplication openURL:url options:@{} completionHandler:done];
}
#ifndef KPS_TESTING
#define KPS_OPENER KPSSystemOpen
#endif
static BOOL KPSPhase2(id runtime,id center);
static void KPSTryOpen(id runtime,KPSState *state,BOOL automatic){
 if(!KPSReady(runtime,state)||(automatic&&state.attempted))return;
 UINavigationController *nav=KPSGet(runtime,@"iosCenterNavigation");
 if(!KPSPhase2(runtime,nav.viewControllers.firstObject))return;
 if(automatic){
  NSString *key=KPSGuidanceKey();if(!key||[KPSGuidanceDefaults() boolForKey:key])return;
  // Claim before opening so duplicate callbacks/relaunch cannot bounce to Settings.
  [KPSGuidanceDefaults() setBool:YES forKey:key];
 }else{NSString *key=KPSGuidanceKey();if(key)[KPSGuidanceDefaults() setBool:YES forKey:key];}
 state.attempted=YES;
 // One fixed root destination. app-settings: opens THIS APP's settings and is unsuitable.
 // iOS may reject this scheme; preserve the native PIN and manual instructions in that case.
 KPS_OPENER([NSURL URLWithString:@"App-prefs:"],^(BOOL accepted){});
}
static BOOL KPSPhase2(id runtime,id center){
 // Read the same four labels the original native refreshSummary just rendered.
 // The screenshot's stage2 is in progress before showPairingPIN: occurs.
 NSArray *labels=KPSGet(center,@"progressStepLabels");
 if(![labels isKindOfClass:NSArray.class]||labels.count!=4)return NO;
 if(![labels[0]isKindOfClass:UILabel.class]||![labels[1]isKindOfClass:UILabel.class])return NO;
 SEL running=NSSelectorFromString(@"fullCheckRunning");
 Method method=class_getInstanceMethod([runtime class],running);if(!method||method_getNumberOfArguments(method)!=2)return NO;
 char type[8]={0};method_getReturnType(method,type,sizeof(type));if(type[0]!='B'&&type[0]!='c')return NO;
 BOOL active=((BOOL(*)(id,SEL))objc_msgSend)(runtime,running);
 return active&&[[(UILabel*)labels[0]text]isEqual:@"Completado"]&&[[(UILabel*)labels[1]text]isEqual:@"En curso"];
}
static void KPSSummary(id center,SEL selector){
 if(KPSOriginalSummary)((void(*)(id,SEL))KPSOriginalSummary)(center,selector);
 id runtime=KPSRuntime();KPSState *state=objc_getAssociatedObject(runtime,KPSStateKey);
 if(state.pairingSession&&(!KPSPhase2(runtime,center)||KernalAppUpdateAccessBlocked()))KPIEnd(state);
 // Prepare the system activity while foreground, BEFORE a PIN may arrive from background.
 // This is deliberately independent from Settings guidance and its one-time preference.
 UINavigationController *nav=KPSGet(runtime,@"iosCenterNavigation");
 if(state&&KPSPhase2(runtime,center)&&KPSReady(runtime,state)&&nav.viewControllers.firstObject==center&&[(UIViewController*)center viewIfLoaded].window==state.host.viewIfLoaded.window&&!state.host.presentedViewController&&!nav.presentedViewController&&![(UIViewController*)center presentedViewController])KPIBegin(state,NO);
 // Step 2 also validates an existing pairing. Its status alone must NEVER open Settings.
}
static void KPSDecorate(id runtime,KPSState *state,NSString *pin,NSUInteger generation,NSUInteger remaining){
 if(generation!=state.generation||!KPSReady(runtime,state))return;
 UINavigationController *nav=KPSGet(runtime,@"iosCenterNavigation");if(!KPSPhase2(runtime,nav.viewControllers.firstObject))return;
 UIViewController *top=KPSGet(runtime,@"topController");
 for(NSUInteger i=0;i<8&&top.presentedViewController;i++)top=top.presentedViewController;
 UIAlertController *alert=[top isKindOfClass:UIAlertController.class]?(id)top:nil;
 NSString *expected=[NSString stringWithFormat:@"PIN: %@",pin];
 if(!alert||![alert.message containsString:expected]||![alert.message containsString:@"Emparejar con KERNAL"]||alert.viewIfLoaded.window!=state.host.viewIfLoaded.window){
  if(remaining)dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.15*NSEC_PER_SEC)),dispatch_get_main_queue(),^{KPSDecorate(runtime,state,pin,generation,remaining-1);});
  return;
 }
 if(objc_getAssociatedObject(alert,KPSDecoratedKey))return;
 objc_setAssociatedObject(alert,KPSDecoratedKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
 NSString *key=KPSGuidanceKey();BOOL first=key&&![KPSGuidanceDefaults() boolForKey:key];
 alert.message=[alert.message stringByAppendingString:first?@"\n\nPrimera vinculación: se intentará abrir Configuración. Entra en Privacidad y seguridad > Modo de desarrollador. Si no se abre, hazlo manualmente. Vuelve a KERNAL para consultar el PIN.":@"\n\nAbre Configuración solo si necesitas emparejar de nuevo: Privacidad y seguridad > Modo de desarrollador. Si ya está vinculado, las próximas sincronizaciones continúan dentro de KERNAL."];
 __weak id weakRuntime=runtime;__weak KPSState *weakState=state;
 [alert addAction:[UIAlertAction actionWithTitle:@"Abrir Configuración" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){
  dispatch_async(dispatch_get_main_queue(),^{id current=weakRuntime;KPSState *s=weakState;if(current&&s&&s.generation==generation)KPSTryOpen(current,s,NO);});
 }]];
 // Preserve the original PIN dialog. It stays available when the user returns from Settings.
 if(first)dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.4*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
  if(generation==state.generation&&alert.presentingViewController&&!alert.isBeingDismissed)KPSTryOpen(runtime,state,YES);
 });
}
static void KPSShowPIN(id runtime,SEL selector,id pin){
 if(KPSOriginalPIN)((void(*)(id,SEL,id))KPSOriginalPIN)(runtime,selector,pin);
 if(!KPSPINValid(pin))return;
 dispatch_async(dispatch_get_main_queue(),^{
  KPSState *state=objc_getAssociatedObject(runtime,KPSStateKey);
  UINavigationController *nav=KPSGet(runtime,@"iosCenterNavigation");
  if(state&&KPSPhase2(runtime,nav.viewControllers.firstObject)){if(KPSReady(runtime,state))KPIBegin(state,YES);KPIPIN(state,pin);}
  if(state)KPSDecorate(runtime,state,pin,state.generation,3);
 });
}
static void KPSPrepare(id center,SEL selector){
 id runtime=KPSRuntime();KPSState *state=objc_getAssociatedObject(runtime,KPSStateKey);
 if(state&&KPSReady(runtime,state)){KPIEnd(state);state.generation++;state.attempted=NO;state.islandAttempts=0;state.islandClosed=NO;}
 if(KPSOriginalPrepare)((void(*)(id,SEL))KPSOriginalPrepare)(center,selector);
}
static BOOL KPSHook(Class cls,NSString *name,IMP replacement,IMP *previous,unsigned count){
 Method m=class_getInstanceMethod(cls,NSSelectorFromString(name));if(!m||method_getNumberOfArguments(m)!=count)return NO;
 char type[8]={0};method_getReturnType(m,type,sizeof(type));if(type[0]!='v')return NO;
 *previous=method_getImplementation(m);
 if(!class_addMethod(cls,NSSelectorFromString(name),replacement,method_getTypeEncoding(m)))*previous=method_setImplementation(class_getInstanceMethod(cls,NSSelectorFromString(name)),replacement);
 return YES;
}
static void KPSInstall(UIViewController *host){
 if(![host isKindOfClass:NSClassFromString(@"MainViewController")]||!host.viewIfLoaded.window)return;
 id runtime=KPSRuntime();if(!runtime)return;
 KPSState *state=objc_getAssociatedObject(runtime,KPSStateKey);
 if(!state){state=KPSState.new;state.host=host;objc_setAssociatedObject(runtime,KPSStateKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}else state.host=host;
 KPIInstallURL();if(KernalAppUpdateAccessBlocked())KPIEnd(state);
 static BOOL installed;
 if(!installed&&KPSHook([runtime class],@"showPairingPIN:",(IMP)KPSShowPIN,&KPSOriginalPIN,3)){
  KPSHook(NSClassFromString(@"KernalIOSCenterController"),@"prepareAutomatically",(IMP)KPSPrepare,&KPSOriginalPrepare,2);
  KPSHook(NSClassFromString(@"KernalIOSCenterController"),@"refreshSummary",(IMP)KPSSummary,&KPSOriginalSummary,2);installed=YES;
 }
}
