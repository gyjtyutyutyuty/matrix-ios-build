#define KR_RANK_FIXTURE 1
#define KU_MANDATORY_FIXTURE 1
#import "KernalMenuR54.m"
static NSInteger Requests,Loads;static NSMutableDictionary *Counts;static NSData *PNG;
static void Check(BOOL ok,const char *why){if(!ok){fprintf(stderr,"PROFILE_R48_FAIL %s\n",why);exit(1);}}
@interface FakeFrame:NSObject
@property(nonatomic,strong)NSURLRequest *request;
@end
@implementation FakeFrame @end
@interface FakeMessage:NSObject
@property(nonatomic,strong)WKWebView *webView;
@property(nonatomic,strong)FakeFrame *frameInfo;
@property(nonatomic,strong)NSDictionary *body;
@end
@implementation FakeMessage @end
@interface CountCharacter:KCCharacter @end
@implementation CountCharacter
-(void)loadClothing:(NSDictionary *)slots forUID:(NSString *)uid{Loads++;[super loadClothing:slots forUID:uid];}
@end
@interface ImagesProtocol:NSURLProtocol @end
@implementation ImagesProtocol
+(BOOL)canInitWithRequest:(NSURLRequest *)r{return YES;}
+(NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)r{return r;}
-(void)startLoading{Requests++;NSString *path=self.request.URL.path;NSInteger n=[Counts[path]integerValue]+1;Counts[path]=@(n);BOOL fail=[path hasSuffix:@"TOP"]&&n==1;NSData *data=fail?[NSData data]:PNG;[self.client URLProtocol:self didReceiveResponse:[[NSHTTPURLResponse alloc]initWithURL:self.request.URL statusCode:fail?503:200 HTTPVersion:@"HTTP/1.1"headerFields:@{@"Content-Type":@"image/png"}]cacheStoragePolicy:NSURLCacheStorageNotAllowed];[self.client URLProtocol:self didLoadData:data];[self.client URLProtocolDidFinishLoading:self];}
-(void)stopLoading{}
@end
@interface ProfileDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow *window;
@property(nonatomic,strong)CountCharacter *bridge;
@end
@implementation ProfileDelegate
-(BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts{
 Counts=NSMutableDictionary.new;PNG=[NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"Weapon1"ofType:@"png"]];Check(PNG.length>32,"real PNG fixture exists");self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];UIViewController *vc=UIViewController.new;self.window.rootViewController=vc;[self.window makeKeyAndVisible];
 NSString *uid=@"237724291";[NSUserDefaults.standardUserDefaults setObject:uid forKey:@"FFAssets53.ActiveUID"];self.bridge=CountCharacter.new;self.bridge.uid=uid;self.bridge.controller=vc;self.bridge.web=WKWebView.new;
 NSURLSessionConfiguration *config=NSURLSessionConfiguration.ephemeralSessionConfiguration;config.protocolClasses=@[ImagesProtocol.class];self.bridge.session=[NSURLSession sessionWithConfiguration:config];self.bridge.cookie=[NSHTTPCookie cookieWithProperties:@{NSHTTPCookieDomain:KCOrigin().host,NSHTTPCookiePath:@"/",NSHTTPCookieName:@"fixture",NSHTTPCookieValue:@"fixture"}];
 FakeMessage *message=FakeMessage.new;message.webView=self.bridge.web;message.frameInfo=FakeFrame.new;message.frameInfo.request=[NSURLRequest requestWithURL:KCOrigin()];message.body=@{@"kind":@"profile",@"uid":uid,@"name":@"Fixture",@"region":@"US",@"stats":@{@"level":@99},@"slots":@{@"HEAD":@"/v1/art/HEAD",@"TOP":@"/v1/art/TOP",@"PANTS":@"/v1/art/PANTS",@"SHOES":@"/v1/art/SHOES"},@"accountArt":@{@"AVATAR":@"/v1/art/AVATAR",@"BANNER":@"/v1/art/BANNER"}};
 for(int i=0;i<100;i++)[self.bridge userContentController:nil didReceiveScriptMessage:(id)message];Check(Loads==1,"100 identical poll events accepted once");
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC),dispatch_get_main_queue(),^{
  Check(Requests==7&&self.bridge.pendingImages.count==6,"only six image downloads plus one bounded retry");Check([Counts[@"/v1/art/TOP"]integerValue]==2,"transient failure retried exactly once");
  for(int i=0;i<100;i++)[self.bridge userContentController:nil didReceiveScriptMessage:(id)message];Check(Requests==7,"completed images not downloaded again");
  NSMutableDictionary *changed=message.body.mutableCopy;NSMutableDictionary *slots=[changed[@"slots"]mutableCopy];slots[@"HEAD"]=@"/v1/art/NEW-HEAD";changed[@"slots"]=slots;message.body=changed;[self.bridge userContentController:nil didReceiveScriptMessage:(id)message];
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.3*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
   Check(Requests==8&&self.bridge.pendingImages.count==6,"changed image URL fetches only changed slot");
   [self.bridge stop];Check(!self.bridge.lastProfileEvent&&!self.bridge.imageRequests&&!self.bridge.imageAttempts&&!self.bridge.imagePaths,"UID lifecycle clears dedup and retry state");
   printf("PROFILE_R48_PASS identical_events=200 image_requests=8 initial_images=6 transient_retry=1 changed_slot_only=1 cancellation_resets=1 real_network_calls=0\n");fflush(stdout);exit(0);
  });
 });return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(ProfileDelegate.class));}}
