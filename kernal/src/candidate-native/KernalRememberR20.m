// Remember only a credential accepted by the existing login. Every cold entry
// still invokes the original handleLogin and its normal remote validation.
#import <UIKit/UIKit.h>
#import <Security/Security.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "KernalLicenseLease.m"

static IMP KROriginalHandle,KROriginalSuccess,KROriginalAppear;
static const void *KRAttemptKey=&KRAttemptKey;
static NSUInteger KREpoch;
static BOOL KRAutomaticAttempted,KRSessionSuppressed;

static NSDictionary *KRQuery(void) {
    return @{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService:@"com.kernal.ios.remember.r20",
        (__bridge id)kSecAttrAccount:@"last-accepted-license",
        (__bridge id)kSecAttrSynchronizable:@NO};
}
static NSString *KRNormalized(id value) {
    if(![value isKindOfClass:NSString.class])return nil;
    NSString *key=[value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSData *bytes=[key dataUsingEncoding:NSUTF8StringEncoding];
    if(key.length<1||key.length>256||!bytes.length||bytes.length>1024)return nil;
    if([key rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)return nil;
    return key;
}
static NSString *KRRead(void) {
    NSMutableDictionary *q=KRQuery().mutableCopy;
    q[(__bridge id)kSecReturnData]=@YES;q[(__bridge id)kSecMatchLimit]=(__bridge id)kSecMatchLimitOne;
    CFTypeRef value=NULL;
    OSStatus status=SecItemCopyMatching((__bridge CFDictionaryRef)q,&value);
    if(status!=errSecSuccess||!value){if(value)CFRelease(value);return nil;}
    id data=CFBridgingRelease(value);
    if(![data isKindOfClass:NSData.class]||[data length]>1024)return nil;
    return KRNormalized([[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding]);
}
static BOOL KRSave(NSString *key) {
    key=KRNormalized(key);if(!key)return NO;
    NSDictionary *attrs=@{(__bridge id)kSecValueData:[key dataUsingEncoding:NSUTF8StringEncoding],
        (__bridge id)kSecAttrAccessible:(__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly};
    OSStatus status=SecItemUpdate((__bridge CFDictionaryRef)KRQuery(),(__bridge CFDictionaryRef)attrs);
    if(status==errSecItemNotFound){
        NSMutableDictionary *item=KRQuery().mutableCopy;[item addEntriesFromDictionary:attrs];
        status=SecItemAdd((__bridge CFDictionaryRef)item,NULL);
    }
    return status==errSecSuccess;
}
static void KRForget(void) {
    KLSForget();
    // Suppress automatic entry for this process even if Keychain is unavailable.
    KREpoch++;KRSessionSuppressed=YES;KRAutomaticAttempted=YES;
    SecItemDelete((__bridge CFDictionaryRef)KRQuery());
}
static id KRGet(id obj,NSString *name) {
    SEL sel=NSSelectorFromString(name);
    return [obj respondsToSelector:sel]?((id(*)(id,SEL))objc_msgSend)(obj,sel):nil;
}
static BOOL KRFlag(id obj,NSString *name) {
    SEL sel=NSSelectorFromString(name);
    return [obj respondsToSelector:sel]&&((BOOL(*)(id,SEL))objc_msgSend)(obj,sel);
}
static void KRHandle(id controller,SEL selector) {
    id field=KRGet(controller,@"keyField");
    NSString *key=[field respondsToSelector:@selector(text)]?KRNormalized([field text]):nil;
    // Immutable snapshot of the exact credential submitted to normal validation.
    objc_setAssociatedObject(controller,KRAttemptKey,key?@{@"key":key,@"epoch":@(KREpoch)}:nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    ((void(*)(id,SEL))KROriginalHandle)(controller,selector);
}
static void KRSuccess(id controller,SEL selector) {
    NSDictionary *attempt=objc_getAssociatedObject(controller,KRAttemptKey);
    if(NSThread.isMainThread&&KRFlag(controller,@"serverFinished")&&KRFlag(controller,@"serverSuccess")&&
       !KRFlag(controller,@"transitionTriggered")&&attempt&&[attempt[@"epoch"] unsignedIntegerValue]==KREpoch) {
        KRSave(attempt[@"key"]);
        objc_setAssociatedObject(controller,KRAttemptKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    ((void(*)(id,SEL))KROriginalSuccess)(controller,selector);
}
static void KRAppear(id controller,SEL selector,BOOL animated) {
    ((void(*)(id,SEL,BOOL))KROriginalAppear)(controller,selector,animated);
    if(!NSThread.isMainThread||KRAutomaticAttempted||KRSessionSuppressed)return;
    UIViewController *vc=controller;
    if(!vc.viewIfLoaded.window||vc.presentedViewController||KRGet(controller,@"displayLink")||
       KRFlag(controller,@"transitionTriggered"))return;
    id field=KRGet(controller,@"keyField");
    if(![field isKindOfClass:UITextField.class]||[field isFirstResponder]||[[field text] length])return;
    NSString *saved=KRRead();if(!saved)return;
    KRAutomaticAttempted=YES;
    [field setText:saved];
    // Dynamic dispatch preserves KC license capture and R19's original loading.
    ((void(*)(id,SEL))objc_msgSend)(controller,NSSelectorFromString(@"handleLogin"));
}
static void KRInstall(void) {
    KLSInstall(KRRead);
    if(KROriginalHandle)return;
    Class cls=NSClassFromString(@"LoginViewController");if(!cls)return;
    SEL handle=NSSelectorFromString(@"handleLogin"),success=NSSelectorFromString(@"executeSuccessTransition"),appear=@selector(viewDidAppear:);
    Method h=class_getInstanceMethod(cls,handle),s=class_getInstanceMethod(cls,success),a=class_getInstanceMethod(cls,appear);
    if(!h||!s||!a||method_getNumberOfArguments(h)!=2||method_getNumberOfArguments(s)!=2||method_getNumberOfArguments(a)!=3)return;
    KROriginalHandle=method_getImplementation(h);KROriginalSuccess=method_getImplementation(s);KROriginalAppear=method_getImplementation(a);
    if(!class_addMethod(cls,handle,(IMP)KRHandle,method_getTypeEncoding(h)))KROriginalHandle=method_setImplementation(class_getInstanceMethod(cls,handle),(IMP)KRHandle);
    if(!class_addMethod(cls,success,(IMP)KRSuccess,method_getTypeEncoding(s)))KROriginalSuccess=method_setImplementation(class_getInstanceMethod(cls,success),(IMP)KRSuccess);
    if(!class_addMethod(cls,appear,(IMP)KRAppear,method_getTypeEncoding(a)))KROriginalAppear=method_setImplementation(class_getInstanceMethod(cls,appear),(IMP)KRAppear);
}
