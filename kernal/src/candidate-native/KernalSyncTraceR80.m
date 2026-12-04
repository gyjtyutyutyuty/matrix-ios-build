// Observes the existing pipeline. Never pairs, starts a tunnel, changes permission,
// clicks a button, resets state or invokes a completion on the engine's behalf.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>

@interface KRSTrace:NSObject
@property(nonatomic,copy)NSString *run;
@property(nonatomic)BOOL active;
@property(nonatomic)NSTimeInterval start,lastChange;
@property(nonatomic,strong)NSMutableDictionary *error;
@property(nonatomic,strong)NSArray *stepStates;
@property(nonatomic,strong)NSMutableArray *stepTimes;
@property(nonatomic,copy)NSString *lastMethod;
+(instancetype)shared;
@end
@implementation KRSTrace
+(instancetype)shared{static KRSTrace *s;static dispatch_once_t once;dispatch_once(&once,^{s=self.new;s.error=NSMutableDictionary.new;});return s;}
@end
static NSString *KRSCode(id input){
 if(![input isKindOfClass:NSString.class]||[input length]>64)return nil;NSString *v=[input uppercaseString];
 if([v rangeOfString:@"^[A-Z_][A-Z0-9_]{0,63}$"options:NSRegularExpressionSearch].location==NSNotFound||[v rangeOfString:@"^[A-F0-9]{24,}$"options:NSRegularExpressionSearch].location!=NSNotFound)return nil;return v;
}
// Passive observation only: no Runtime swizzling, block inspection or replacement.
static void KRSReadSnapshot(void){
 id runtime=KPSRuntime();SEL selector=NSSelectorFromString(@"diagnosticsSnapshot");Method method=class_getInstanceMethod([runtime class],selector);char type[16]={0};if(!method||method_getNumberOfArguments(method)!=2)return;method_getReturnType(method,type,sizeof(type));if(strcmp(type,"@"))return;
 id snapshot=((id(*)(id,SEL))objc_msgSend)(runtime,selector);if(![snapshot isKindOfClass:NSDictionary.class]||[snapshot count]>32)return;
 static NSDictionary *previous;NSMutableDictionary *next=NSMutableDictionary.new;
 for(id key in snapshot){NSString *name=KRSCode(key);id value=snapshot[key];if(!name||![value isKindOfClass:NSDictionary.class])continue;NSString *state=KRSCode(value[@"state"]),*code=KRSCode(value[@"code"]);NSMutableDictionary *attrs=[@{@"area":@"ios",@"diagnostic_key":name}mutableCopy];if(state)attrs[@"diagnostic_state"]=state;if(code)attrs[@"diagnostic_code"]=code;else if(KDGInteger(value[@"code"]))attrs[@"code"]=value[@"code"];next[name]=attrs;if(![attrs isEqual:previous[name]])KDGEvent(@"sync.diagnostic",[state isEqual:@"FAILED"]||[state isEqual:@"ERROR"]?@"warning":@"info",attrs);
 }previous=next.copy;
}
static void KRSObserveSummary(id center){
 KRSReadSnapshot();NSArray *labels=[center respondsToSelector:NSSelectorFromString(@"progressStepLabels")]?((id(*)(id,SEL))objc_msgSend)(center,NSSelectorFromString(@"progressStepLabels")):nil;if(![labels isKindOfClass:NSArray.class]||labels.count!=4)return;
 KRSTrace *t=KRSTrace.shared;NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;@synchronized(t){NSMutableArray *next=NSMutableArray.new;if(!t.stepTimes)t.stepTimes=[@[@(now),@(now),@(now),@(now)]mutableCopy];
 for(NSUInteger i=0;i<4;i++){NSString *label=[labels[i]isKindOfClass:UILabel.class]?[(UILabel*)labels[i]text]:nil;NSString *state=[label isEqual:@"Completado"]?@"ready":[label isEqual:@"En curso"]?@"running":[label isEqual:@"Pendiente"]?@"queued":@"unknown";[next addObject:state];if(t.stepStates.count==4&&[state isEqual:t.stepStates[i]])continue;NSMutableDictionary *a=[@{@"area":@"ios",@"step_number":@(i+1),@"diagnostic_state":state.uppercaseString,@"duration_ms":@((long long)(MAX(0,now-[t.stepTimes[i]doubleValue])*1000)),@"available":@([state isEqual:@"unknown"]?0:1)}mutableCopy];if(t.run)a[@"parent_id"]=t.run;if(![state isEqual:@"unknown"])a[@"state"]=state;KDGEvent(@"sync.step",@"info",a);t.stepTimes[i]=@(now);t.lastChange=now;}t.stepStates=next.copy;}
}
static void KRSInstall(void){
 static dispatch_once_t once;dispatch_once(&once,^{KDGEvent(@"sync.coverage",@"info",@{@"area":@"ios",@"hooked":@0,@"expected_hooks":@0,@"flags":@1});});
}
