#import <Foundation/Foundation.h>
#import "KernalPresenceR51.m"
static NSUInteger Requests,Callbacks;static NSInteger Status=200;static NSDictionary *Last;
static void Check(BOOL yes,const char *why){if(!yes){fprintf(stderr,"PRESENCE_FAIL %s\n",why);exit(1);}}
@interface PresenceProtocol:NSURLProtocol @end
@implementation PresenceProtocol
+(BOOL)canInitWithRequest:(NSURLRequest *)r{return YES;}
+(NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)r{return r;}
-(void)startLoading{
    Requests++;NSData *body=self.request.HTTPBody;
    if(!body){NSMutableData *b=NSMutableData.new;NSInputStream *stream=self.request.HTTPBodyStream;[stream open];uint8_t bytes[256];NSInteger n;while((n=[stream read:bytes maxLength:sizeof(bytes)])>0)[b appendBytes:bytes length:n];[stream close];body=b;}
    Last=[NSJSONSerialization JSONObjectWithData:body options:0 error:nil];
    Check([self.request.URL.host isEqual:@"fixture.invalid"]&&[self.request.URL.path isEqual:@"/v1/kernal/heartbeat"],"only fixed origin heartbeat");
    Check(self.request.allHTTPHeaderFields[@"Authorization"]==nil,"no owner credential");
    NSData *data=[NSJSONSerialization dataWithJSONObject:@{@"ok":@YES,@"refresh_after":@300}options:0 error:nil];
    [self.client URLProtocol:self didReceiveResponse:[[NSHTTPURLResponse alloc]initWithURL:self.request.URL statusCode:Status HTTPVersion:@"HTTP/1.1"headerFields:@{}]cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    [self.client URLProtocol:self didLoadData:data];[self.client URLProtocolDidFinishLoading:self];
}
-(void)stopLoading{}
@end
static void Wait(BOOL(^ready)(void)){NSDate *end=[NSDate dateWithTimeIntervalSinceNow:2];while(!ready()&&end.timeIntervalSinceNow>0)[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];Check(ready(),"callback timed out");}
int main(){@autoreleasepool{
 KPClient *c=KPClient.new;c.origin=[NSURL URLWithString:@"https://fixture.invalid"];c.uid=@"237724291";c.activation=@"inactive";c.foreground=YES;
 c.cookie=[NSHTTPCookie cookieWithProperties:@{NSHTTPCookieName:@"__Host-avatar_session",NSHTTPCookieValue:@"fixture",NSHTTPCookiePath:@"/",NSHTTPCookieDomain:@"fixture.invalid",NSHTTPCookieSecure:@YES}];
 NSURLSessionConfiguration *config=NSURLSessionConfiguration.ephemeralSessionConfiguration;config.protocolClasses=@[PresenceProtocol.class];c.session=[NSURLSession sessionWithConfiguration:config];
 c.received=^(BOOL revalidate,NSUInteger interval){Callbacks++;Check(revalidate==(Status==401),"revalidation only for401");if(!revalidate)Check(interval==300,"server owns interval");};
 [c send];for(int i=0;i<20;i++)[c send];Wait(^BOOL{return Callbacks==1;});Check(Requests==1,"no overlapping heartbeats");
 Check(Last.count==5&&[Last[@"uid"]isEqual:@"237724291"]&&[Last[@"revision"]isEqual:@57]&&[Last[@"foreground"]isEqual:@YES],"bounded UID scoped payload");
 c.foreground=NO;[c send];Wait(^BOOL{return Callbacks==2;});Check([Last[@"foreground"]isEqual:@NO],"background is distinct from activation");
 Status=401;c.foreground=YES;[c send];Wait(^BOOL{return Callbacks==3;});
 NSUInteger old=c.generation;[c stop];Check(!c.task&&!c.cookie&&!c.session&&!c.received&&c.generation==old+1,"stop clears session and invalidates callbacks");
 [c send];Check(Requests==3,"stopped client sends nothing");
 puts("PRESENCE_R51_PASS tests=8 fake_requests=3 real_network=0");
}}
