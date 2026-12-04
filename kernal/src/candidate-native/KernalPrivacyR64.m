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
@property(nonatomic)BOOL phase2Pending;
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
 state.pairingSession=nil;
}
static void KPIBegin(KPSState *state){
 if(!state||state.pairingSession||!KPSActive()||KernalAppUpdateAccessBlocked())return;
 state.pairingSession=NSUUID.UUID.UUIDString;id manager=KPIManager();SEL start=NSSelectorFromString(@"beginSession:");
 if([manager respondsToSelector:start])((BOOL(*)(id,SEL,id))objc_msgSend)(manager,start,state.pairingSession);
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
// Fixed destinations only. No server-supplied URL or canOpenURL query.
static void KPSManualGuide(id runtime,KPSState *state);
static void KPSOpenAt(id runtime,KPSState *state,NSUInteger generation,NSUInteger index,void(^opener)(NSURL *,void(^)(BOOL))){
 if(generation!=state.generation||!KPSReady(runtime,state))return;
 NSArray<NSString*> *links=@[@"App-prefs:root=Privacy",@"App-prefs:Privacy",UIApplicationOpenSettingsURLString];
 if(index>=links.count){KPSManualGuide(runtime,state);return;}
 opener([NSURL URLWithString:links[index]],^(BOOL accepted){
  if(accepted)return; // Accepted means iOS handled the URL; it does not prove which Settings page appeared.
  dispatch_async(dispatch_get_main_queue(),^{KPSOpenAt(runtime,state,generation,index+1,opener);});
 });
}
#ifndef KPS_TESTING
#define KPS_OPENER KPSSystemOpen
#endif
static void KPSTryOpen(id runtime,KPSState *state,BOOL automatic){
 if(!KPSReady(runtime,state)||(automatic&&state.attempted))return;
 KPIBegin(state);state.attempted=YES;KPSOpenAt(runtime,state,state.generation,0,^(NSURL *url,void(^done)(BOOL)){KPS_OPENER(url,done);});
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
static BOOL KPSOwnedPhase2(id runtime,KPSState *state,id center){
 UINavigationController *nav=KPSGet(runtime,@"iosCenterNavigation");
 if(!KPSReady(runtime,state)||![nav isKindOfClass:UINavigationController.class]||nav.viewControllers.firstObject!=center||!KPSPhase2(runtime,center))return NO;
 UIViewController *top=KPSGet(runtime,@"topController");
 UIView *content=[(UIViewController*)center viewIfLoaded];
 BOOL ownTop=top==center||top==nav||top==state.host||top==state.host.viewIfLoaded.window.rootViewController;
 return ownTop&&content.window==state.host.viewIfLoaded.window&&!content.hidden&&content.alpha>.01&&!state.host.presentedViewController&&!nav.presentedViewController&&![(UIViewController*)center presentedViewController];
}
static void KPSManualGuide(id runtime,KPSState *state){
 UINavigationController *nav=KPSGet(runtime,@"iosCenterNavigation");if(![nav isKindOfClass:UINavigationController.class])return;UIViewController *center=nav.viewControllers.firstObject;
 if(!KPSOwnedPhase2(runtime,state,center))return;
 UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"Abre Configuración" message:@"No se pudo abrir Configuración automáticamente. Ve a Configuración > Privacidad y seguridad > Modo de desarrollador. La sincronización no se marca como completada por abrir Ajustes." preferredStyle:UIAlertControllerStyleAlert];
 [alert addAction:[UIAlertAction actionWithTitle:@"Cerrar" style:UIAlertActionStyleCancel handler:nil]];
 __weak id weakRuntime=runtime;__weak KPSState *weakState=state;
 [alert addAction:[UIAlertAction actionWithTitle:@"Abrir Configuración" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){dispatch_async(dispatch_get_main_queue(),^{id rt=weakRuntime;KPSState *s=weakState;if(rt&&s)KPSTryOpen(rt,s,NO);});}]];
 [state.host presentViewController:alert animated:YES completion:nil];
}
static void KPSSummary(id center,SEL selector){
 if(KPSOriginalSummary)((void(*)(id,SEL))KPSOriginalSummary)(center,selector);
 id runtime=KPSRuntime();KPSState *state=objc_getAssociatedObject(runtime,KPSStateKey);
 if(state.pairingSession&&(!KPSPhase2(runtime,center)||KernalAppUpdateAccessBlocked()))KPIEnd(state);
 if(!state||state.attempted||state.phase2Pending||!KPSOwnedPhase2(runtime,state,center))return;
 state.phase2Pending=YES;NSUInteger generation=state.generation;
 dispatch_async(dispatch_get_main_queue(),^{
  if(generation!=state.generation)return;
  state.phase2Pending=NO;
  if(KPSOwnedPhase2(runtime,state,center))KPSTryOpen(runtime,state,YES);
 });
}
static void KPSDecorate(id runtime,KPSState *state,NSString *pin,NSUInteger generation,NSUInteger remaining){
 if(generation!=state.generation||!KPSReady(runtime,state))return;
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
 alert.message=[alert.message stringByAppendingString:@"\n\nSe intentará abrir Privacidad y seguridad. Si iOS muestra otra pantalla, ve a Ajustes > Privacidad y seguridad > Modo de desarrollador. Puedes volver a KERNAL para consultar el PIN."];
 __weak id weakRuntime=runtime;__weak KPSState *weakState=state;
 [alert addAction:[UIAlertAction actionWithTitle:@"Abrir Privacidad y seguridad" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){
  dispatch_async(dispatch_get_main_queue(),^{id current=weakRuntime;KPSState *s=weakState;if(current&&s&&s.generation==generation)KPSTryOpen(current,s,NO);});
 }]];
 // Preserve the original PIN dialog. It stays available when the user returns from Settings.
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.4*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
  if(generation==state.generation&&alert.presentingViewController&&!alert.isBeingDismissed)KPSTryOpen(runtime,state,YES);
 });
}
static void KPSShowPIN(id runtime,SEL selector,id pin){
 if(KPSOriginalPIN)((void(*)(id,SEL,id))KPSOriginalPIN)(runtime,selector,pin);
 if(!KPSPINValid(pin))return;
 dispatch_async(dispatch_get_main_queue(),^{
  KPSState *state=objc_getAssociatedObject(runtime,KPSStateKey);
  UINavigationController *nav=KPSGet(runtime,@"iosCenterNavigation");
  if(state&&KPSPhase2(runtime,nav.viewControllers.firstObject))KPIPIN(state,pin);
  if(state)KPSDecorate(runtime,state,pin,state.generation,3);
 });
}
static void KPSPrepare(id center,SEL selector){
 id runtime=KPSRuntime();KPSState *state=objc_getAssociatedObject(runtime,KPSStateKey);
 if(state&&KPSReady(runtime,state)){KPIEnd(state);state.generation++;state.attempted=NO;state.phase2Pending=NO;}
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
