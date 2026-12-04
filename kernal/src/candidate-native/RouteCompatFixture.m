#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include <string.h>

typedef void *KId; typedef void *KSEL; typedef signed char KBOOL; typedef long KInteger;
extern void FFKActivate(KId,KSEL,KId), FFKRestore(KId,KSEL,KId);
extern KBOOL FFKReplaceShader(KId,KSEL,KInteger,KId*), FFKReplaceCache(KId,KSEL,KId,KId*);
extern KId FFKFreeFireDataContainer(KId,KSEL);
extern void FFKMainViewDidLoad(KId,KSEL);
static int major=26, head=2, weapon=2, containerState=2, bridge=0, ready=0, prepared=0;
static int originalCalls, bridgeCalls, callbackCalls, callbackSuccess, exactArguments;
static NSString *build=@"24A435", *lastError, *callbackMessage;
static id expectedManager,expectedCompletion,expectedZone; static SEL expectedCommand;
static KId *expectedError;
@interface UIDevice:NSObject
+(id)currentDevice; -(NSString*)systemVersion;
@end
@implementation UIDevice
+(id)currentDevice {static id x; if(!x)x=[UIDevice new];return x;}
-(NSString*)systemVersion{return [NSString stringWithFormat:@"%d.0",major];}
@end
@interface AssetManager:NSObject
+(id)shared; -(void)setLastContainerError:(NSString*)error;
@end
@implementation AssetManager
+(id)shared {static id x;if(!x)x=[AssetManager new];return x;}
-(void)setLastContainerError:(NSString*)error {lastError=error;}
@end
static int routeMode;
@interface FixtureFiles:NSObject
+(id)defaultManager; -(BOOL)isReadableFileAtPath:(NSString*)p; -(BOOL)fileExistsAtPath:(NSString*)p;
@end
@implementation FixtureFiles
+(id)defaultManager {static id x;if(!x)x=[FixtureFiles new];return x;}
-(int)state:(NSString*)p {
    if(routeMode==1&&[p containsString:@"contentcache"]&&![p hasSuffix:@".CUSTOM~3D"]){fprintf(stderr,"WRONG ROUTE\n");exit(1);}if([p containsString:@"assetindexer"])return head;if([p containsString:@"shaders."])return weapon;return containerState;}
-(BOOL)isReadableFileAtPath:(NSString*)p {return [self state:p]==2;}
-(BOOL)fileExistsAtPath:(NSString*)p {return [self state:p]>0;}
@end
static Class lookup(const char *name) {return strcmp(name,"NSFileManager")==0?[FixtureFiles class]:objc_getClass(name);}
static int fakeSysctl(const char *name,void *out,unsigned long *size,void *in,unsigned long n) {
    const char *b=build.UTF8String; if(*size<strlen(b)+1)return -1;strcpy(out,b);*size=strlen(b)+1;return 0;
}

static const char *TestRoute(int kind) {return routeMode==2?NULL:kind?"Documents/contentcache/Optional/ios/gameassetbundles/shaders.CUSTOM~3D":"Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/assetindexer.CUSTOM~3D";}
void *TestSymbol(const char *name) {
    if(routeMode&&!strcmp(name,"KernalConfiguredAssetRelativePath"))return TestRoute;
    if(!strcmp(name,"objc_getClass"))return lookup;
    if(!strcmp(name,"sysctlbyname"))return fakeSysctl;
    return dlsym(RTLD_DEFAULT,name);
}
typedef void(*Completion)(int,const char*,void*);
static void start(Completion cb,void *ctx) {bridgeCalls++;cb(prepared,prepared?0:"FIXTURE_PREPARE_FAILED",ctx);}
static int runtimeReady(void){return ready;}
static const char *currentContainer(void){return "/fixture";}
static int replace(const char*a,const char*b,const char*c,char**e){bridgeCalls++;return 0;}
static int restore(char**e){bridgeCalls++;return 0;}
static void noop(void){}
void *TestBridgeSymbol(const char *name) {
    if(!bridge)return 0;
    if(!strcmp(name,"KCStartVPNAndPrepare"))return start;
    if(!strcmp(name,"KCAirliftRuntimeReady"))return runtimeReady;
    if(!strcmp(name,"KCCurrentContainerPath"))return currentContainer;
    if(!strcmp(name,"KCReplaceFile"))return replace;
    if(!strcmp(name,"KCRestoreAll"))return restore;
    return noop;
}
KId FFKOriginalFreeFireDataContainer(KId m,KSEL s){return containerState?(KId)@"/fixture":0;}
void FFKOriginalActivate(KId m,KSEL s,KId c){originalCalls++;exactArguments=(m==(KId)expectedManager&&s==(KSEL)expectedCommand&&c==(KId)expectedCompletion);}
void FFKOriginalRestore(KId m,KSEL s,KId c){originalCalls++;exactArguments=(m==(KId)expectedManager&&s==(KSEL)expectedCommand&&c==(KId)expectedCompletion);}
KBOOL FFKOriginalReplaceShader(KId m,KSEL s,KInteger o,KId *e){originalCalls++;exactArguments=(m==(KId)expectedManager&&s==(KSEL)expectedCommand&&o==7&&e==expectedError);return 1;}
KBOOL FFKOriginalReplaceCache(KId m,KSEL s,KId z,KId *e){originalCalls++;exactArguments=(m==(KId)expectedManager&&s==(KSEL)expectedCommand&&z==(KId)expectedZone&&e==expectedError);return 1;}
void FFKOriginalHandleURL(KId m,KSEL s,KId u,KId c){originalCalls++;}
void FFKOriginalMainViewDidLoad(KId m,KSEL s){originalCalls++;}

static NSDictionary *run(NSString *name,NSString *operation) {
    originalCalls=bridgeCalls=callbackCalls=callbackSuccess=exactArguments=0;lastError=callbackMessage=nil;
    expectedManager=[AssetManager shared];expectedCommand=NSSelectorFromString([operation stringByAppendingString:@"WithCompletion:"]);expectedZone=@"zone";
    void(^completion)(KBOOL,NSString*)=^(KBOOL success,NSString *message){callbackCalls++;callbackSuccess=success;callbackMessage=message;};
    expectedCompletion=completion;KId error=nil;expectedError=&error;int result=-1;
    if([operation isEqual:@"activate"])FFKActivate((KId)expectedManager,(KSEL)expectedCommand,(KId)completion);
    else if([operation isEqual:@"restore"])FFKRestore((KId)expectedManager,(KSEL)expectedCommand,(KId)completion);
    else if([operation isEqual:@"shader"])result=FFKReplaceShader((KId)expectedManager,(KSEL)expectedCommand,7,&error);
    else if([operation isEqual:@"cache"])result=FFKReplaceCache((KId)expectedManager,(KSEL)expectedCommand,(KId)expectedZone,&error);
    else if([operation isEqual:@"container"])result=FFKFreeFireDataContainer((KId)expectedManager,(KSEL)expectedCommand)!=0;
    else if([operation isEqual:@"main"])FFKMainViewDidLoad((KId)expectedManager,(KSEL)expectedCommand);
    return @{ @"case":name,@"operation":operation,@"major":@(major),@"original_calls":@(originalCalls),@"bridge_calls":@(bridgeCalls),@"callback_calls":@(callbackCalls),@"callback_success":@(callbackSuccess),@"exact_arguments":@(exactArguments),@"result":@(result),@"last_error":lastError?:@"",@"callback_message":callbackMessage?:@""};
}
int main(void){routeMode=atoi(getenv("ROUTES_MODE")?:"0");@autoreleasepool {
    NSMutableArray *rows=[NSMutableArray array];
    NSArray *ops=@[@"activate",@"restore",@"shader",@"cache",@"container",@"main"];
    NSArray *conditions=@[@[@"valid",@2,@2,@2],@[@"no-container",@0,@2,@2],@[@"missing-head",@2,@0,@2],@[@"unreadable-head",@2,@1,@2],@[@"missing-weapon",@2,@2,@0],@[@"unreadable-weapon",@2,@2,@1]];
    for(NSNumber *os in @[@26,@27,@25,@28]) {
        major=os.intValue;
        for(NSString *b in @[@"24A5355q",@"24A5370h",@"24A5380h",@"24A5390f",@"24A435",@"UNKNOWN"]) {
            if(major!=27&&![b isEqual:@"UNKNOWN"])continue;build=b;
            for(NSArray *condition in conditions){containerState=[condition[1] intValue];head=[condition[2] intValue];weapon=[condition[3] intValue];bridge=ready=prepared=0;
                for(NSString *op in ops)[rows addObject:run([NSString stringWithFormat:@"%@-%@-%@",os,b,condition[0]],op)];
            }
        }
    }
    major=27;build=@"24A435";containerState=0;head=weapon=2;bridge=1;
    for(NSNumber *r in @[@0,@1])for(NSNumber *p in @[@0,@1]) {ready=r.intValue;prepared=p.intValue;
        for(NSString *op in @[@"activate",@"restore",@"container"])[rows addObject:run([NSString stringWithFormat:@"27-airlift-ready%@-prepared%@",r,p],op)];
    }
    NSData *json=[NSJSONSerialization dataWithJSONObject:rows options:NSJSONWritingPrettyPrinted error:0];fwrite(json.bytes,1,json.length,stdout);puts("");
}return 0;}
