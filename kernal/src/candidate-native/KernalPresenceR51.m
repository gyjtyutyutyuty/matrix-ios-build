#import "KernalRelease.h"
// Presence reports state, not proof of device identity. No owner/provider key.
#import <Foundation/Foundation.h>

@interface KPClient:NSObject<NSURLSessionTaskDelegate>
@property(nonatomic,strong) NSURL *origin;
@property(nonatomic,strong) NSURLSession *session;
@property(nonatomic,strong) NSURLSessionTask *task;
@property(nonatomic,strong) NSHTTPCookie *cookie;
@property(nonatomic,copy) NSString *uid;
@property(nonatomic,copy) NSString *activation;
@property(nonatomic,copy) void(^received)(BOOL,NSUInteger);
@property(nonatomic) NSUInteger generation;
@property(nonatomic) BOOL foreground;
-(void)send;
-(void)stop;
@end
@implementation KPClient
-(void)urlSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void(^)(NSURLRequest *))completion {completion(nil);}
-(void)send {
    if(self.task||!self.cookie||!self.uid.length||![self.origin.scheme isEqual:@"https"])return;
    if(!self.session){NSURLSessionConfiguration *c=NSURLSessionConfiguration.ephemeralSessionConfiguration;c.URLCache=nil;c.URLCredentialStorage=nil;c.HTTPCookieStorage=nil;c.HTTPShouldSetCookies=NO;c.timeoutIntervalForRequest=15;c.timeoutIntervalForResource=20;self.session=[NSURLSession sessionWithConfiguration:c delegate:self delegateQueue:nil];}
    NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"/v1/kernal/heartbeat" relativeToURL:self.origin]];
    r.HTTPMethod=@"POST";[r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [r setValue:[NSString stringWithFormat:@"%@=%@",self.cookie.name,self.cookie.value]forHTTPHeaderField:@"Cookie"];
    r.HTTPBody=[NSJSONSerialization dataWithJSONObject:@{@"uid":self.uid,@"region":@"US",@"foreground":@(self.foreground),@"activation":self.activation?:@"unknown",@"revision":@(KERNAL_RELEASE_REVISION)} options:0 error:nil];
    NSUInteger generation=self.generation;__weak typeof(self) weak=self;
    self.task=[self.session dataTaskWithRequest:r completionHandler:^(NSData *data,NSURLResponse *response,NSError *error){dispatch_async(dispatch_get_main_queue(),^{
        KPClient *s=weak;if(!s||generation!=s.generation)return;s.task=nil;
        NSInteger code=[response isKindOfClass:NSHTTPURLResponse.class]?[(NSHTTPURLResponse *)response statusCode]:0;
        if(code==401){if(s.received)s.received(YES,0);return;}
        if(error||code!=200||data.length>4096)return;
        NSDictionary *body=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if(![body isKindOfClass:NSDictionary.class]||![body[@"ok"]isEqual:@YES]||![body[@"refresh_after"]isKindOfClass:NSNumber.class])return;
        NSInteger interval=[body[@"refresh_after"]integerValue];
        if(interval<90||interval>360000)return;
        if(s.received)s.received(NO,(NSUInteger)interval);
    });}];[self.task resume];
}
-(void)stop {self.generation++;[self.task cancel];self.task=nil;[self.session invalidateAndCancel];self.session=nil;self.cookie=nil;self.received=nil;}
-(void)dealloc {[self stop];}
@end

static NSString *KPActivation(void){
    NSString *support=NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,NSUserDomainMask,YES).firstObject;
    NSString *path=[support stringByAppendingPathComponent:@"KERNAL/ActivationOrder-v1.plist"];
    NSDictionary *attributes=[NSFileManager.defaultManager attributesOfItemAtPath:path error:nil];
    if(!attributes)return @"inactive";
    if(![attributes[NSFileType]isEqual:NSFileTypeRegular]||[attributes[NSFileSize]unsignedLongLongValue]>4096)return @"unknown";
    NSDictionary *record=[NSDictionary dictionaryWithContentsOfFile:path];NSString *state=record[@"state"];
    return [record[@"version"]isEqual:@1]&&([state isEqual:@"active"]||[state isEqual:@"inactive"])?state:@"unknown";
}
