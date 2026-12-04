// UI navigation only. Does not enable Developer Mode, pair, mark steps complete or change access policy.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
extern BOOL KernalAppUpdateAccessBlocked(void);
static const void *KPSStateKey=&KPSStateKey,*KPSDecoratedKey=&KPSDecoratedKey;
static IMP KPSOriginalPIN,KPSOriginalPrepare;
@interface KPSState:NSObject
@property(nonatomic,weak)UIViewController *host;
@property(nonatomic)BOOL attempted;
@property(nonatomic)NSUInteger generation;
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
static void KPSSystemOpen(NSURL *url,void(^done)(BOOL)){
 [UIApplication.sharedApplication openURL:url options:@{} completionHandler:done];
}
// Fixed destinations only. No server-supplied URL or canOpenURL query.
static void KPSOpenAt(id runtime,KPSState *state,NSUInteger generation,NSUInteger index,void(^opener)(NSURL *,void(^)(BOOL))){
 if(generation!=state.generation||!KPSReady(runtime,state))return;
 NSArray<NSString*> *links=@[@"App-prefs:root=Privacy",@"App-prefs:Privacy",UIApplicationOpenSettingsURLString];
 if(index>=links.count)return;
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
 state.attempted=YES;KPSOpenAt(runtime,state,state.generation,0,^(NSURL *url,void(^done)(BOOL)){KPS_OPENER(url,done);});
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
  if(state)KPSDecorate(runtime,state,pin,state.generation,3);
 });
}
static void KPSPrepare(id center,SEL selector){
 id runtime=KPSRuntime();KPSState *state=objc_getAssociatedObject(runtime,KPSStateKey);
 if(state&&KPSReady(runtime,state)){state.generation++;state.attempted=NO;}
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
 static BOOL installed;
 if(!installed&&KPSHook([runtime class],@"showPairingPIN:",(IMP)KPSShowPIN,&KPSOriginalPIN,3)){
  KPSHook(NSClassFromString(@"KernalIOSCenterController"),@"prepareAutomatically",(IMP)KPSPrepare,&KPSOriginalPrepare,2);installed=YES;
 }
}
