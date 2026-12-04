// UI containment only. No compatibility checks, activation or game-file operations.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
static const NSInteger KNIFirst=0x46535010,KNIIOSTag=0x46535011,KNILast=0x46535014;
static const void *KNIStateKey=&KNIStateKey,*KNIHookKey=&KNIHookKey;
extern BOOL KernalAppUpdateAccessBlocked(void);
static IMP KNIOriginalDidAppear;
static IMP KNIOriginalSelect,KNIOriginalPresent,KNIOriginalDismiss,KNIOriginalButton,KNIOriginalGesture,KNIOriginalSelected,KNIOriginalClose,KNIOriginalAppear;
@interface KNITabState:NSObject
@property(nonatomic,weak)UIViewController *host;
@property(nonatomic,weak)UIView *navigation;
@property(nonatomic)NSInteger selected;
@property(nonatomic)BOOL presentationPending;
@property(nonatomic)BOOL visibilityRepairing;
@end
@implementation KNITabState @end
static id KNIGet(id target,NSString *name){SEL s=NSSelectorFromString(name);return [target respondsToSelector:s]?((id(*)(id,SEL))objc_msgSend)(target,s):nil;}
static id KNIRuntime(void){return KNIGet(NSClassFromString(@"KernalCompatRuntime"),@"shared");}
static KNITabState *KNIState(id runtime){KNITabState *s=objc_getAssociatedObject(runtime,KNIStateKey);return s.host.viewIfLoaded.window?s:nil;}
static BOOL KNIKnownButton(KNITabState *s,id sender){return [sender isKindOfClass:UIButton.class]&&[sender tag]>=KNIFirst&&[sender tag]<=KNILast&&sender==[s.navigation viewWithTag:[sender tag]];}
static void KNILabels(KNITabState *s){
 UIButton *button=(id)[s.navigation viewWithTag:KNIIOSTag];if(![button isKindOfClass:UIButton.class])return;
 for(NSNumber *n in @[@0,@1,@2,@4]) [button setTitle:@"iOS" forState:n.unsignedIntegerValue];
 for(UIView *view in button.subviews)if([view isKindOfClass:UILabel.class]&&[[(UILabel*)view text]isEqual:@"Spotify"])((UILabel*)view).text=@"iOS";
 button.accessibilityLabel=@"iOS";
 id label=KNIGet(KNIRuntime(),@"iosTabLabel");if([label isKindOfClass:UILabel.class])[(UILabel*)label setText:@"iOS"];
}
static UINavigationController *KNIOwnedCenter(id runtime,KNITabState *s){
 id nav=KNIGet(runtime,@"iosCenterNavigation");Class center=NSClassFromString(@"KernalIOSCenterController");
 if(!s||![nav isKindOfClass:UINavigationController.class]||!center||![[nav viewControllers].firstObject isKindOfClass:center])return nil;
 // Only this app's embedded child may be detached. Never dismiss a picker/alert/other scene.
 if([nav parentViewController]!=s.host||[nav viewIfLoaded].superview!=s.host.viewIfLoaded)return nil;
 return nav;
}
static void KNIRestoreVisibility(id runtime,KNITabState *s){
 // The legacy appearance filter hides non-host controllers. Never change that
 // filter: only repair this owned, selected and authorized native center tree.
 if(!s||s.visibilityRepairing||s.selected!=KNIIOSTag||KernalAppUpdateAccessBlocked())return;
 UIView *host=s.host.viewIfLoaded;UIWindow *window=host.window;
 if(!host||host.hidden||host.alpha<=.01||!window||window.hidden||window.alpha<=.01||s.navigation.window!=window||s.host.presentedViewController||s.host.isBeingDismissed)return;
 UIViewController *root=window.rootViewController;
 BOOL ownRoot=root==s.host||([root isKindOfClass:UINavigationController.class]&&[[(UINavigationController*)root viewControllers]containsObject:s.host]);
 if(!ownRoot)return;
 UINavigationController *nav=KNIOwnedCenter(runtime,s);UIViewController *center=nav.viewControllers.firstObject;
 UIView *container=nav.viewIfLoaded,*content=center.viewIfLoaded;
 if(!nav||!content||center.parentViewController!=nav||container.window!=window||nav.isBeingDismissed||center.isBeingDismissed)return;
 s.visibilityRepairing=YES;
 @try{
  if(container.hidden)container.hidden=NO;
  if(content.hidden)content.hidden=NO;
  [host layoutIfNeeded];[container layoutIfNeeded];
  // Keep the native bottom navigation usable, without raising the host window
  // or touching update/security overlays, login, alerts or unrelated children.
  if(s.navigation.superview==host){
   NSArray *children=host.subviews;NSUInteger a=[children indexOfObject:container],b=[children indexOfObject:s.navigation];
   if(a!=NSNotFound&&b!=NSNotFound&&(a+1!=b))[host insertSubview:container belowSubview:s.navigation];
  }
 }@finally{s.visibilityRepairing=NO;}
}
static BOOL KNICloseOwned(id runtime,KNITabState *s){
 UINavigationController *nav=KNIOwnedCenter(runtime,s);if(!nav)return NO;
 [nav willMoveToParentViewController:nil];[nav beginAppearanceTransition:NO animated:NO];
 [nav.view removeFromSuperview];[nav removeFromParentViewController];[nav endAppearanceTransition];
 if(KNIGet(runtime,@"iosCenterNavigation")==nav){SEL set=NSSelectorFromString(@"setIosCenterNavigation:");if([runtime respondsToSelector:set])((void(*)(id,SEL,id))objc_msgSend)(runtime,set,nil);}
 return YES;
}
static void KNISelect(id navigation,SEL selector,id sender){
 KNITabState *s=objc_getAssociatedObject(navigation,KNIStateKey);BOOL known=KNIKnownButton(s,sender);
 if(known){KDGEvent(@"ui.tab",@"info",@{@"tag":@([sender tag]),@"phase":@"request"});s.selected=[sender tag];if(s.selected!=KNIIOSTag)KNICloseOwned(KNIRuntime(),s);}
 if(KNIOriginalSelect)((void(*)(id,SEL,id))KNIOriginalSelect)(navigation,selector,sender);
 if(known){
  KNILabels(s);
  if(s.selected==KNIIOSTag&&[(UIButton*)sender isSelected]){
   id runtime=KNIRuntime();SEL supported=NSSelectorFromString(@"isIOS27OrLater"),open=NSSelectorFromString(@"presentIOSCenter");
   if([runtime respondsToSelector:supported]&&((BOOL(*)(id,SEL))objc_msgSend)(runtime,supported)&&[runtime respondsToSelector:open]){
    // A native custom-button block may run BEFORE ffStage2Select:. Selection
    // itself therefore owns opening; it never depends on a second tap/callback.
    [[s.host.viewIfLoaded viewWithTag:0x4653B000]removeFromSuperview];
    ((void(*)(id,SEL))objc_msgSend)(runtime,open);
   }
  }
 }
}
static void KNIChooseIOS(KNITabState *s){
 UIButton *button=(id)[s.navigation viewWithTag:KNIIOSTag];if(!KNIKnownButton(s,button))return;
 s.selected=KNIIOSTag;
 if(!button.selected&&[s.navigation respondsToSelector:NSSelectorFromString(@"ffStage2Select:")])((void(*)(id,SEL,id))objc_msgSend)(s.navigation,NSSelectorFromString(@"ffStage2Select:"),button);
 KNILabels(s);
}
static void KNIButton(id runtime,SEL selector,id sender){KNIChooseIOS(KNIState(runtime));if(KNIOriginalButton)((void(*)(id,SEL,id))KNIOriginalButton)(runtime,selector,sender);}
static void KNIGesture(id runtime,SEL selector,id gesture){
 if([gesture isKindOfClass:UIGestureRecognizer.class]&&[(UIGestureRecognizer*)gesture state]==UIGestureRecognizerStateRecognized)KNIChooseIOS(KNIState(runtime));
 if(KNIOriginalGesture)((void(*)(id,SEL,id))KNIOriginalGesture)(runtime,selector,gesture);
}
static void KNIPresent(id runtime,SEL selector){
 KNITabState *s=KNIState(runtime);
 if(s&&(s.selected!=KNIIOSTag||s.presentationPending))return;
 if(s)s.presentationPending=YES;
 if(KNIOriginalPresent)((void(*)(id,SEL))KNIOriginalPresent)(runtime,selector);
 // Legacy presentation is queued on main. A newer tab choice wins when it completes.
 __weak KNITabState *weak=s;
 dispatch_async(dispatch_get_main_queue(),^{KNITabState *current=weak;current.presentationPending=NO;if(current&&current.selected!=KNIIOSTag)KNICloseOwned(runtime,current);else KNIRestoreVisibility(runtime,current);KNILabels(current);});
}
static void KNIDismiss(id runtime,SEL selector){
 KNITabState *s=KNIState(runtime);
 if(KNICloseOwned(runtime,s))return;
 if(!KNIGet(runtime,@"iosCenterNavigation")&&s)return;
 if(KNIOriginalDismiss)((void(*)(id,SEL))KNIOriginalDismiss)(runtime,selector);
}
static void KNISelected(id runtime,SEL selector,BOOL selected){
 KNITabState *s=KNIState(runtime);
 // Legacy close completion used to select Basic Aim after a newer tab had won.
 if(s&&(s.selected!=KNIIOSTag||!selected))return;
 if(KNIOriginalSelected)((void(*)(id,SEL,BOOL))KNIOriginalSelected)(runtime,selector,selected);
}
static void KNICloseCenter(id center,SEL selector){
 KNITabState *s=KNIState(KNIRuntime());UINavigationController *owned=KNIOwnedCenter(KNIRuntime(),s);
 UIButton *basic=(id)[s.navigation viewWithTag:KNIFirst];
 if(owned&&[owned.viewControllers containsObject:center]&&KNIKnownButton(s,basic)){
  ((void(*)(id,SEL,id))objc_msgSend)(s.navigation,NSSelectorFromString(@"ffStage2Select:"),basic);return;
 }
 if(KNIOriginalClose)((void(*)(id,SEL))KNIOriginalClose)(center,selector);
}
static void KNIAppearance(UIViewController *center,SEL selector,BOOL animated){
 if(KNIOriginalAppear)((void(*)(id,SEL,BOOL))KNIOriginalAppear)(center,selector,animated);
 UINavigationBar *bar=center.navigationController.navigationBar;
 center.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
 UINavigationBarAppearance *a=UINavigationBarAppearance.new;[a configureWithOpaqueBackground];
 a.backgroundColor=[UIColor colorWithRed:0 green:.035 blue:.055 alpha:1];
 a.titleTextAttributes=@{NSForegroundColorAttributeName:UIColor.whiteColor};a.largeTitleTextAttributes=a.titleTextAttributes;
 bar.standardAppearance=a;bar.scrollEdgeAppearance=a;bar.compactAppearance=a;
 bar.tintColor=[UIColor colorWithRed:0 green:.72 blue:1 alpha:1];
 KNIRestoreVisibility(KNIRuntime(),KNIState(KNIRuntime()));
}
static void KNIDidAppear(UIViewController *center,SEL selector,BOOL animated){
 if(KNIOriginalDidAppear)((void(*)(id,SEL,BOOL))KNIOriginalDidAppear)(center,selector,animated);
 KNIRestoreVisibility(KNIRuntime(),KNIState(KNIRuntime()));
}
static BOOL KNIHook(Class cls,NSString *name,IMP replacement,IMP *previous,unsigned count){
 SEL selector=NSSelectorFromString(name);Method method=class_getInstanceMethod(cls,selector);if(!method||method_getNumberOfArguments(method)!=count)return NO;
 char type[8]={0};method_getReturnType(method,type,sizeof(type));if(type[0]!='v')return NO;
 *previous=method_getImplementation(method);
 if(!class_addMethod(cls,selector,replacement,method_getTypeEncoding(method)))*previous=method_setImplementation(class_getInstanceMethod(cls,selector),replacement);
 return YES;
}
static void KNIInstall(UIViewController *host,UIView *navigation){
 if(!host||!navigation||![host isKindOfClass:NSClassFromString(@"MainViewController")])return;
 id runtime=KNIRuntime();if(!runtime)return;
 KNITabState *s=objc_getAssociatedObject(navigation,KNIStateKey);
 if(!s){s=KNITabState.new;s.host=host;s.navigation=navigation;s.selected=KNIFirst;
  for(NSInteger t=KNIFirst;t<=KNILast;t++){UIButton *b=(id)[navigation viewWithTag:t];if([b isKindOfClass:UIButton.class]&&b.selected){s.selected=t;break;}}
  objc_setAssociatedObject(navigation,KNIStateKey,s,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
 }
 objc_setAssociatedObject(runtime,KNIStateKey,s,OBJC_ASSOCIATION_RETAIN_NONATOMIC);KNILabels(s);
 if(!objc_getAssociatedObject(navigation.class,KNIHookKey)&&KNIHook(navigation.class,@"ffStage2Select:",(IMP)KNISelect,&KNIOriginalSelect,3))objc_setAssociatedObject(navigation.class,KNIHookKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
 Class cls=object_getClass(runtime)?[runtime class]:Nil;
 if(!objc_getAssociatedObject(cls,KNIHookKey)){
  KNIHook(cls,@"presentIOSCenter",(IMP)KNIPresent,&KNIOriginalPresent,2);KNIHook(cls,@"dismissIOSCenter",(IMP)KNIDismiss,&KNIOriginalDismiss,2);
  KNIHook(cls,@"handleIOSButton:",(IMP)KNIButton,&KNIOriginalButton,3);KNIHook(cls,@"handleIOSTabGesture:",(IMP)KNIGesture,&KNIOriginalGesture,3);
  KNIHook(cls,@"setIOSTabSelected:",(IMP)KNISelected,&KNIOriginalSelected,3);objc_setAssociatedObject(cls,KNIHookKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
 }
 Class center=NSClassFromString(@"KernalIOSCenterController");
 if(center&&!objc_getAssociatedObject(center,KNIHookKey)){
  KNIHook(center,@"closeCenter",(IMP)KNICloseCenter,&KNIOriginalClose,2);KNIHook(center,@"viewWillAppear:",(IMP)KNIAppearance,&KNIOriginalAppear,3);KNIHook(center,@"viewDidAppear:",(IMP)KNIDidAppear,&KNIOriginalDidAppear,3);objc_setAssociatedObject(center,KNIHookKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
 }
 if(s.selected!=KNIIOSTag)KNICloseOwned(runtime,s);else KNIRestoreVisibility(runtime,s);
}
