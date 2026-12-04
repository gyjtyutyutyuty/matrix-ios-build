#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
static BOOL blocked;
BOOL KernalAppUpdateAccessBlocked(void){return blocked;}
static NSString *KCEnteredLicense=@"fixture-only",*KDProfileUID,*KDProfileName,*KDProfileRegion;
static NSDictionary *KDProfileStats,*KDProfileImages;
static BOOL KCValidUID(NSString *s){return s.length>0;}
static NSString *KCFingerprint(void){return @"00000000-0000-0000-0000-000000000001";}
#import "KernalRecargasR29.m"
static NSUInteger Posts,Loads;static NSString *Mode=@"hang";static NSMutableArray *Cases;
static void Check(BOOL b,NSString *name){if(!b){fprintf(stderr,"R54_RECARGA_FAIL %s\n",name.UTF8String);exit(1);}[Cases addObject:name];}
static void Pump(double t){[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:t]];}
@interface R57RechargeProtocol:NSURLProtocol @end
@implementation R57RechargeProtocol
+(BOOL)canInitWithRequest:(NSURLRequest*)r{return YES;}
+(NSURLRequest*)canonicalRequestForRequest:(NSURLRequest*)r{return r;}
-(void)startLoading{Posts++;if([Mode isEqual:@"hang"])return;
 NSHTTPURLResponse *r=[[NSHTTPURLResponse alloc]initWithURL:self.request.URL statusCode:200 HTTPVersion:@"HTTP/1.1"headerFields:@{@"Content-Type":@"application/json",@"Set-Cookie":@"__Host-kr_session=fixture; Path=/; Secure; HttpOnly; SameSite=Strict"}];
 [self.client URLProtocol:self didReceiveResponse:r cacheStoragePolicy:NSURLCacheStorageNotAllowed];[self.client URLProtocol:self didLoadData:[@"{\"ok\":true}"dataUsingEncoding:NSUTF8StringEncoding]];[self.client URLProtocolDidFinishLoading:self];}
-(void)stopLoading{}
@end
@interface FakeWeb:WKWebView @end
@implementation FakeWeb
-(WKNavigation*)loadRequest:(NSURLRequest*)r{Loads++;return nil;}
-(WKNavigation*)reload{Loads++;return nil;}
-(void)evaluateJavaScript:(NSString*)js completionHandler:(void(^)(id,NSError*))done{if(done)done(@YES,nil);}
@end
@interface TestRecharge:KARecharge
@property(nonatomic)NSTimeInterval timeout;
@end
@implementation TestRecharge
-(NSURLSessionConfiguration*)sessionConfiguration{NSURLSessionConfiguration *c=[super sessionConfiguration];c.protocolClasses=@[R57RechargeProtocol.class];return c;}
-(WKWebView*)makeWebView:(WKWebViewConfiguration*)cfg{return [[FakeWeb alloc]initWithFrame:self.panel.bounds configuration:cfg];}
-(NSTimeInterval)openingTimeout{return self.timeout?:45;}
@end
@interface Delegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow *window;
@end
@implementation Delegate
-(BOOL)application:(UIApplication*)app didFinishLaunchingWithOptions:(NSDictionary*)opts{
 Cases=NSMutableArray.new;self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];UIViewController *vc=UIViewController.new;self.window.rootViewController=vc;[self.window makeKeyAndVisible];UIView *anchor=[[UIView alloc]initWithFrame:CGRectMake(0,80,390,600)];anchor.tag=0x46535001;[vc.view addSubview:anchor];
 TestRecharge *c=TestRecharge.new;c.controller=vc;c.active=YES;[c start];Pump(.15);Check(c.loading&&Posts==1,@"hanging authentication is in flight");
 NSUInteger generation=c.generation;[c suspend];Check(!c.loading&&!c.active&&c.needsReconnect&&c.generation>generation,@"leaving during authentication cancels loading state");
 Mode=@"success";c.active=YES;[c start];Pump(.8);Check(Posts==2&&c.web&&Loads==1&&c.loading,@"return starts a new authenticated opening and waits for navigation");
 [c webView:c.web didFinishNavigation:nil];Pump(.05);Check(!c.loading&&c.webReady&&c.status.hidden,@"successful navigation clears loading exactly after page ready");
 WKWebView *kept=c.web;c.loading=YES;[c suspend];Check(c.web==kept&&c.needsReconnect&&!c.loading,@"leaving during navigation preserves web storage and permits renewal");
 c.active=YES;[c start];Pump(.5);Check(c.web==kept&&Loads==2,@"renewal reuses same web view rather than erasing uncertain receipt");
 [c webView:c.web didFailNavigation:nil withError:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorNetworkConnectionLost userInfo:nil]];Check(!c.loading&&!c.retry.hidden&&c.needsReconnect,@"committed navigation error exposes retry");
 [c webViewWebContentProcessDidTerminate:c.web];Check(!c.loading&&!c.retry.hidden&&c.needsReconnect,@"WebKit termination cannot leave connecting forever");
 NSUInteger stale=c.generation;[c failOpening:@"old"generation:stale-1];Check(c.generation==stale,@"stale failure cannot cancel newer attempt");
 Mode=@"hang";c.timeout=.05;[c start];Pump(.2);Check(!c.loading&&!c.retry.hidden&&c.needsReconnect,@"overall deadline covers an authentication or cookie navigation stall");
 NSUInteger count=Posts;blocked=YES;[c start];Pump(.05);Check(Posts==count,@"mandatory security gate blocks reconnect");blocked=NO;
 [c stop];Check(!c.active&&!c.loading&&!c.web&&c.panel.hidden,@"logout clears session and cancels deadlines");
 printf("%s\n",[[NSString alloc]initWithData:[NSJSONSerialization dataWithJSONObject:@{@"status":@"PASS",@"cases":Cases,@"count":@(Cases.count),@"real_network":@0,@"purchases":@0}options:0 error:nil]encoding:NSUTF8StringEncoding].UTF8String);fflush(stdout);exit(0);return YES;
}
@end
int main(int argc,char**argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(Delegate.class));}}
