// Extend only the two original successful-login transition animations.
// MainViewController is still created by the original licensed transition,
// underneath the original loading overlay, so its model bridge can work now.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>

static IMP KLOriginalSuccess,KLOriginalAnimation,KLOriginalHandle;
static const void *KLFirstAnimation,*KLSecondAnimation;
static __thread BOOL KLInSuccess;
static const void *KLStartedKey=&KLStartedKey;
static const void *KLFinishingKey=&KLFinishingKey;
static const NSTimeInterval KLExtraSeconds=5.0;

// Scale only the existing plain UIView used as the loading fill. The native
// progress value and its authentication/error decisions remain untouched.
@interface KLNativeLoadingFillR19 : UIView @end
@implementation KLNativeLoadingFillR19
- (void)setFrame:(CGRect)frame {
    if(![objc_getAssociatedObject(self,KLFinishingKey) boolValue])frame.size.width*=.90;
    [super setFrame:frame];
}
@end

// Stable block ABI; these addresses belong to the two original animation
// blocks in the unchanged LoginViewController executeSuccessTransition.
static const void *KLInvoke(id block) {
    if(!block)return NULL;
    struct KLBlock {void *isa;int flags;int reserved;void *invoke;};
    return ((const struct KLBlock *)(__bridge const void *)block)->invoke;
}
static BOOL KLMatches(id animations) {
    const void *invoke=KLInvoke(animations);
    return KLInSuccess&&invoke&&(invoke==KLFirstAnimation||invoke==KLSecondAnimation);
}
static void KLAnimate(id cls,SEL selector,NSTimeInterval duration,NSTimeInterval delay,
                      UIViewAnimationOptions options,void(^animations)(void),void(^completion)(BOOL)) {
    if(KLMatches(animations))delay+=KLExtraSeconds;
    ((void(*)(id,SEL,NSTimeInterval,NSTimeInterval,UIViewAnimationOptions,id,id))KLOriginalAnimation)
        (cls,selector,duration,delay,options,animations,completion);
}
static id KLGet(id controller,NSString *name) {
    SEL selector=NSSelectorFromString(name);
    return [controller respondsToSelector:selector]?((id(*)(id,SEL))objc_msgSend)(controller,selector):nil;
}
static BOOL KLFlag(id controller,NSString *name) {
    SEL selector=NSSelectorFromString(name);
    return [controller respondsToSelector:selector]&&((BOOL(*)(id,SEL))objc_msgSend)(controller,selector);
}
static void KLHandle(id controller,SEL selector) {
    objc_setAssociatedObject(controller,KLStartedKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    ((void(*)(id,SEL))KLOriginalHandle)(controller,selector);
    UIView *fill=KLGet(controller,@"progressBarFill");
    if(object_getClass(fill)==UIView.class)object_setClass(fill,KLNativeLoadingFillR19.class);
    if(object_getClass(fill)==KLNativeLoadingFillR19.class)
        objc_setAssociatedObject(fill,KLFinishingKey,@NO,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void KLSuccess(id controller,SEL selector) {
    // Never start, repeat or simulate authentication. Errors keep their exact
    // original path and receive no extra wait.
    UIView *overlay=KLGet(controller,@"loadingOverlay");
    UIView *track=KLGet(controller,@"progressBarTrack"),*fill=KLGet(controller,@"progressBarFill");
    BOOL extend=NSThread.isMainThread&&KLFlag(controller,@"serverFinished")&&KLFlag(controller,@"serverSuccess")&&
        !KLFlag(controller,@"transitionTriggered")&&!objc_getAssociatedObject(controller,KLStartedKey)&&
        [overlay isKindOfClass:UIView.class]&&overlay.window&&[track isKindOfClass:UIView.class]&&
        [fill isKindOfClass:UIView.class]&&track.bounds.size.width>0;
    if(!extend){((void(*)(id,SEL))KLOriginalSuccess)(controller,selector);return;}
    objc_setAssociatedObject(controller,KLStartedKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(fill,KLFinishingKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGRect frame=fill.frame;frame.size.width=track.bounds.size.width*.90;
    [fill.layer removeAllAnimations];fill.frame=frame;
    BOOL previous=KLInSuccess;KLInSuccess=YES;
    @try {((void(*)(id,SEL))KLOriginalSuccess)(controller,selector);}
    @finally {KLInSuccess=previous;}
    // Native displayLink was invalidated by the original success method.
    // Reuse its fill view, logo, track, overlay and completion callbacks.
    [UIView animateWithDuration:KLExtraSeconds delay:0 options:UIViewAnimationOptionCurveLinear
        animations:^{CGRect end=fill.frame;end.size.width=track.bounds.size.width;fill.frame=end;}
        completion:nil];
}
static void KLInstall(void) {
    if(KLOriginalSuccess)return;
    Class login=NSClassFromString(@"LoginViewController");
    SEL success=NSSelectorFromString(@"executeSuccessTransition");
    Method method=login?class_getInstanceMethod(login,success):NULL;
    SEL handle=NSSelectorFromString(@"handleLogin");
    Method handleMethod=login?class_getInstanceMethod(login,handle):NULL;
    SEL animation=@selector(animateWithDuration:delay:options:animations:completion:);
    Method animate=class_getClassMethod(UIView.class,animation);
    if(!method||!animate||!handleMethod||method_getNumberOfArguments(method)!=2||*method_getTypeEncoding(method)!='v')return;
    KLOriginalSuccess=method_getImplementation(method);
    // Exact offsets verified against the unchanged libFFAssets input:
    // executeSuccessTransition 0xFAC0, animations 0xFE98 and 0xFF54.
    KLFirstAnimation=(const char *)KLOriginalSuccess+0x3d8;
    KLSecondAnimation=(const char *)KLOriginalSuccess+0x494;
    KLOriginalAnimation=method_setImplementation(animate,(IMP)KLAnimate);
    if(!class_addMethod(login,success,(IMP)KLSuccess,method_getTypeEncoding(method)))
        KLOriginalSuccess=method_setImplementation(class_getInstanceMethod(login,success),(IMP)KLSuccess);
    KLOriginalHandle=method_getImplementation(handleMethod);
    if(!class_addMethod(login,handle,(IMP)KLHandle,method_getTypeEncoding(handleMethod)))
        KLOriginalHandle=method_setImplementation(class_getInstanceMethod(login,handle),(IMP)KLHandle);
}
