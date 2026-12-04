// This feature gate does not alter whole-app access or the restoration path.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import <objc/message.h>
#import <objc/runtime.h>
static BOOL KWFEnabled=NO;
static NSInteger KWFGeneration=0;
static NSTimeInterval KWFIssued=0,KWFDeadline=0;
static NSDictionary *KWFStored;
@interface KWFState:NSObject @end
@implementation KWFState @end
static BOOL KWFBoolean(id value){return [value isKindOfClass:NSNumber.class]&&CFGetTypeID((__bridge CFTypeRef)value)==CFBooleanGetTypeID();}
static NSDictionary *KWFQuery(void){return @{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,(__bridge id)kSecAttrService:@"com.kernal.weapon-policy",(__bridge id)kSecAttrAccount:@"v1"};}
static BOOL KWFSave(NSDictionary *value){
 NSData *bytes=[NSJSONSerialization dataWithJSONObject:value options:NSJSONWritingSortedKeys error:nil];if(!bytes)return NO;
 NSMutableDictionary *query=[KWFQuery()mutableCopy];NSDictionary *attrs=@{(__bridge id)kSecValueData:bytes,(__bridge id)kSecAttrAccessible:(__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly};
 OSStatus status=SecItemUpdate((__bridge CFDictionaryRef)query,(__bridge CFDictionaryRef)attrs);
 if(status==errSecItemNotFound){[query addEntriesFromDictionary:attrs];status=SecItemAdd((__bridge CFDictionaryRef)query,NULL);}return status==errSecSuccess;
}
static BOOL KWFLoad(void){
 if(KWFStored)return YES;NSMutableDictionary *q=[KWFQuery()mutableCopy];q[(__bridge id)kSecReturnData]=@YES;CFTypeRef raw=NULL;
 OSStatus status=SecItemCopyMatching((__bridge CFDictionaryRef)q,&raw);
 if(status==errSecItemNotFound){KWFStored=@{@"generation":@0,@"issued_at":@0,@"enabled":@NO};return YES;}
 if(status!=errSecSuccess)return NO;NSData *bytes=CFBridgingRelease(raw);if(bytes.length>4096)return NO;
 NSDictionary *d=[NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil];
 if(![d isKindOfClass:NSDictionary.class]||!KDGInteger(d[@"generation"])||!KDGInteger(d[@"issued_at"])||!KWFBoolean(d[@"enabled"]))return NO;KWFStored=d;return YES;
}
static BOOL KWFAllowed(void){@synchronized(KWFState.class){NSTimeInterval age=NSDate.date.timeIntervalSince1970-KWFIssued;return KWFEnabled&&KWFGeneration>0&&age>=-30&&age<=300&&NSProcessInfo.processInfo.systemUptime<KWFDeadline;}}
__attribute__((visibility("default"))) BOOL KernalWeaponsEnabled(void){return KWFAllowed();}
static BOOL KWFError(NSError **error){if(error)*error=[NSError errorWithDomain:@"KERNAL.WeaponControl"code:1 userInfo:@{NSLocalizedDescriptionKey:@"Las armas están deshabilitadas por el administrador."}];KDGEvent(@"weapon.blocked",@"info",@{@"outcome":@"blocked",@"area":@"weapon"});return NO;}
static void KWFAcceptTrustedPolicy(NSDictionary *policy){
 NSDictionary *f=policy[@"feature_controls"];if(![f isKindOfClass:NSDictionary.class]||![f[@"schema"]isEqual:@1]||!KDGInteger(f[@"generation"])||[f[@"generation"]integerValue]<1||[f[@"generation"]integerValue]>1000000000||!KWFBoolean(f[@"weapons_enabled"])||![f[@"lease_seconds"]isEqual:@300]||!KDGInteger(policy[@"issued_at"]))return;
 @synchronized(KWFState.class){
  if(!KWFLoad())return;NSInteger generation=[f[@"generation"]integerValue];NSTimeInterval issued=[policy[@"issued_at"]doubleValue],age=NSDate.date.timeIntervalSince1970-issued;
  if(age< -30||age>300||generation<[KWFStored[@"generation"]integerValue]||issued<[KWFStored[@"issued_at"]doubleValue]||(generation==[KWFStored[@"generation"]integerValue]&&![f[@"weapons_enabled"]isEqual:KWFStored[@"enabled"]]))return;
  NSDictionary *next=@{@"generation":@(generation),@"issued_at":@(issued),@"enabled":f[@"weapons_enabled"]};if(![next isEqual:KWFStored]&&!KWFSave(next))return;
  BOOL changed=generation!=KWFGeneration||KWFEnabled!=[f[@"weapons_enabled"]boolValue];NSTimeInterval deadline=NSProcessInfo.processInfo.systemUptime+MAX(0,300-MAX(0,age));
  if(issued==KWFIssued&&KWFDeadline>0)deadline=MIN(deadline,KWFDeadline);KWFStored=next;KWFGeneration=generation;KWFIssued=issued;KWFEnabled=[f[@"weapons_enabled"]boolValue];KWFDeadline=deadline;
  if(changed){KDGEvent(@"weapon.policy",@"info",@{@"generation":@(generation),@"available":@(KWFEnabled?1:0),@"area":@"weapon"});dispatch_async(dispatch_get_main_queue(),^{
   // Remote unlock never reactivates a previously selected weapon automatically.
   Class cls=NSClassFromString(@"SelectionManager");id selection=[cls respondsToSelector:@selector(shared)]?((id(*)(id,SEL))objc_msgSend)(cls,@selector(shared)):nil;
   SEL clear=NSSelectorFromString(@"setArmaSelected:");if([selection respondsToSelector:clear])((void(*)(id,SEL,BOOL))objc_msgSend)(selection,clear,NO);
   [NSNotificationCenter.defaultCenter postNotificationName:@"KernalWeaponPolicyChanged"object:nil];
  });}
 }
}
static void(*KWFOriginalSelection)(id,SEL,BOOL);
static BOOL(*KWFOriginalSelected)(id,SEL);
static BOOL(*KWFOriginalNeeded)(id,SEL);
static void(*KWFOriginalToggle)(id,SEL);
static BOOL KWFSelected(id self,SEL sel){return KWFAllowed()&&KWFOriginalSelected(self,sel);}
static BOOL KWFNeeded(id self,SEL sel){return KWFAllowed()&&KWFOriginalNeeded(self,sel);}
static void KWFToggle(id self,SEL sel){if(!KWFAllowed()){KWFError(nil);KWFOriginalSelection(self,NSSelectorFromString(@"setArmaSelected:"),NO);return;}KWFOriginalToggle(self,sel);}
static void KWFSelection(id self,SEL cmd,BOOL selected){if(selected&&!KWFAllowed()){KWFError(nil);KWFOriginalSelection(self,cmd,NO);return;}KDGEvent(@"weapon.selection",@"info",@{@"available":@(selected?1:0),@"area":@"weapon"});KWFOriginalSelection(self,cmd,selected);}
static void KWFInstall(void){
 static BOOL installed=NO;if(installed)return;Class cls=NSClassFromString(@"SelectionManager");SEL sel=NSSelectorFromString(@"setArmaSelected:");Method m=class_getInstanceMethod(cls,sel);if(!m||method_getNumberOfArguments(m)!=3)return;
 char *arg=method_copyArgumentType(m,2),*result=method_copyReturnType(m);BOOL okay=arg&&(arg[0]=='B'||arg[0]=='c')&&result&&result[0]=='v';free(arg);free(result);if(!okay)return;
 KWFOriginalSelection=(void *)method_setImplementation(m,(IMP)KWFSelection);
 for(NSString *name in @[@"armaSelected",@"needsShaderOperation"]){Method getter=class_getInstanceMethod(cls,NSSelectorFromString(name));if(!getter||method_getNumberOfArguments(getter)!=2)continue;char *type=method_copyReturnType(getter);BOOL valid=type&&(type[0]=='B'||type[0]=='c');free(type);if(!valid)continue;if([name isEqual:@"armaSelected"])KWFOriginalSelected=(void *)method_setImplementation(getter,(IMP)KWFSelected);else KWFOriginalNeeded=(void *)method_setImplementation(getter,(IMP)KWFNeeded);}
 Method toggle=class_getInstanceMethod(cls,NSSelectorFromString(@"toggleArma"));if(toggle&&method_getNumberOfArguments(toggle)==2){char *type=method_copyReturnType(toggle);BOOL valid=type&&type[0]=='v';free(type);if(valid)KWFOriginalToggle=(void *)method_setImplementation(toggle,(IMP)KWFToggle);}
 installed=YES;
}
