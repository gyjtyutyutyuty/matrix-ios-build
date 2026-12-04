#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
static BOOL blocked;
BOOL KernalAppUpdateAccessBlocked(void){return blocked;}
#import "KernalPlayerEditorR53.m"
#import "KernalTransportR53.m"
static UIWindow *Window;static NSMutableArray *Cases;
static NSInteger Confirmed,Cancelled,Posts,Gets;static NSString *ConfirmedID,*Mode;static BOOL Foreground=YES;
static void Check(BOOL value,NSString *label){if(!value){fprintf(stderr,"R53_FAIL %s\n",label.UTF8String);exit(1);}}
static void Pump(double seconds){[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];}
static void Pass(NSString *label){[Cases addObject:label];}
static NSDictionary *Profile(NSInteger step){return @{@"uid":@"123",@"name":@"JUGADOR",@"region":@"US",@"stats":@{@"step":@(step)},@"slots":@{}};}
static NSDictionary *Model(void){return @{@"url":@"/v1/characters/AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA/model.glb",@"sha256":[@""stringByPaddingToLength:64 withString:@"a"startingAtIndex:0],@"pieces":@2,@"visualReady":@YES};}
@interface R53Protocol:NSURLProtocol @end
@implementation R53Protocol
+(BOOL)canInitWithRequest:(NSURLRequest *)request{return YES;}
+(NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request{return request;}
-(void)startLoading{
    Check([self.request.URL.host isEqual:@"fixture.invalid"],@"unexpected real network target");NSInteger status=200;NSDictionary *body;
    if([self.request.HTTPMethod isEqual:@"POST"]){Posts++;Check([self.request.URL.path isEqual:@"/v1/characters"],@"unexpected POST");status=[Mode isEqual:@"post-fail"]?503:202;body=@{@"requestId":[Mode isEqual:@"bad-token"]?@"../bad":@"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"};}
    else{Gets++;
        if([Mode isEqual:@"bad-uid"])body=@{@"state":@"running",@"profile":@{@"uid":@"124"}};
        else if([Mode isEqual:@"bad-model"])body=@{@"state":@"ready",@"profile":Profile(1),@"model":@{@"url":@"https://evil.invalid/model.glb",@"sha256":Model()[@"sha256"],@"pieces":@2}};
        else if([Mode isEqual:@"retry"]&&Gets==1){status=503;body=@{@"error":@"fixture"};}
        else if([Mode isEqual:@"legacy"]||[Mode isEqual:@"retry"])body=@{@"state":@"ready",@"profile":Profile(1),@"model":Model()};
        else if([Mode isEqual:@"same-final"]){body=@{@"state":Gets>=2?@"ready":@"running",@"profile":Profile(0),@"statsPending":Gets<2?@YES:@NO,@"model":Model()};}
        else if(Gets==1)body=@{@"state":@"running",@"profile":Profile(0),@"statsPending":@YES};
        else if(Gets==2)body=@{@"state":@"running",@"profile":Profile(1),@"statsPending":@YES,@"model":Model()};
        else body=@{@"state":@"ready",@"profile":Profile(2),@"statsPending":@NO,@"model":Model()};
    }
    NSData *data=[NSJSONSerialization dataWithJSONObject:body options:0 error:nil];NSHTTPURLResponse *response=[[NSHTTPURLResponse alloc]initWithURL:self.request.URL statusCode:status HTTPVersion:@"HTTP/1.1"headerFields:@{@"Content-Type":@"application/json"}];
    [self.client URLProtocol:self didReceiveResponse:response cacheStoragePolicy:NSURLCacheStorageNotAllowed];[self.client URLProtocol:self didLoadData:data];[self.client URLProtocolDidFinishLoading:self];
}
-(void)stopLoading{}
@end
static KNTTransport *Transport(NSString *mode,NSMutableArray *events,NSMutableArray *errors){
    Mode=mode;Posts=Gets=0;Foreground=YES;KNTTransport *transport=KNTTransport.new;NSURLSessionConfiguration *cfg=NSURLSessionConfiguration.ephemeralSessionConfiguration;cfg.protocolClasses=@[R53Protocol.class];transport.session=[NSURLSession sessionWithConfiguration:cfg];transport.origin=[NSURL URLWithString:@"https://fixture.invalid/"];transport.uid=@"123";transport.cookie=[NSHTTPCookie cookieWithProperties:@{NSHTTPCookieName:@"__Host-avatar_session",NSHTTPCookieValue:@"fixture",NSHTTPCookieDomain:@"fixture.invalid",NSHTTPCookiePath:@"/",NSHTTPCookieSecure:@YES}];transport.foreground=^BOOL{return Foreground;};transport.event=^(NSDictionary *event){[events addObject:event];};transport.failure=^(BOOL permanent){[errors addObject:@(permanent)];};return transport;
}
static void Drive(KNTTransport *transport){for(int i=0;i<100&&![transport cancelled];i++){Pump(.02);[transport poll];}Pump(.03);}
static void TransportTests(void){
    NSMutableArray *events=NSMutableArray.new,*errors=NSMutableArray.new;KNTTransport *t=Transport(@"normal",events,errors);[t start];[t start];Drive(t);
    Check(Posts==1&&Gets==3&&events.count==4&&!errors.count,@"progressive event sequence");Check([events[0][@"kind"]isEqual:@"profile"]&&[events[2][@"kind"]isEqual:@"model"]&&[events[3][@"kind"]isEqual:@"profile"],@"profile/model precede complete statistics");[t.session invalidateAndCancel];Pass(@"profile then model then completed statistics; one POST/model event");
    events=NSMutableArray.new;errors=NSMutableArray.new;t=Transport(@"same-final",events,errors);[t start];Drive(t);Check(events.count==3&&[events[0][@"partial"]isEqual:@YES]&&[events.lastObject[@"partial"]isEqual:@NO],@"final completion must survive identical profile data");[t.session invalidateAndCancel];Pass(@"partial statistics completion is emitted without duplicating model");
    for(NSString *mode in @[@"bad-uid",@"bad-model",@"bad-token",@"post-fail"]){events=NSMutableArray.new;errors=NSMutableArray.new;t=Transport(mode,events,errors);[t start];Drive(t);Check(errors.count==1&&Posts==1,@"invalid response must stop without new POST");Check(![events filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *event,NSDictionary *bindings){return [event[@"kind"]isEqual:@"model"];}]].count,@"unsafe model event escaped");[t.session invalidateAndCancel];Pass([@"safe failure: "stringByAppendingString:mode]);}
    events=NSMutableArray.new;errors=NSMutableArray.new;t=Transport(@"legacy",events,errors);[t start];Drive(t);Check(events.count==2&&!errors.count&&Posts==1,@"legacy ready response");[t.session invalidateAndCancel];Pass(@"legacy service response remains supported");
    events=NSMutableArray.new;errors=NSMutableArray.new;t=Transport(@"normal",events,errors);__weak KNTTransport *weak=t;t.event=^(NSDictionary *event){[events addObject:event];[weak cancel];};[t start];Drive(t);Check(events.count==1&&Gets==1&&!errors.count,@"cancel prevents late events");[t.session invalidateAndCancel];Pass(@"UID switch cancels old transport and late events");
    events=NSMutableArray.new;errors=NSMutableArray.new;t=Transport(@"legacy",events,errors);Foreground=NO;[t start];Pump(.1);Check(Posts==0&&Gets==0,@"background cannot start provider job");Foreground=YES;[t start];Drive(t);Check(Posts==1&&!errors.count,@"foreground resume exactly one job");[t.session invalidateAndCancel];Pass(@"background pauses requests and resumes safely");
    events=NSMutableArray.new;errors=NSMutableArray.new;t=Transport(@"retry",events,errors);[t start];for(int i=0;i<50&&Gets<1;i++)Pump(.01);Pump(.15);Check(Gets==1&&Posts==1,@"retry must respect backoff");Pump(2.1);Drive(t);Check(Posts==1&&Gets==2&&errors.count==0,@"GET retry cannot create another job");[t.session invalidateAndCancel];Pass(@"bounded GET retry and no repeated POST");
}
static UIAlertController *Alert(NSString *title){
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleAlert];[alert addTextFieldWithConfigurationHandler:^(UITextField *field){field.text=@"237724291";}];
    __weak UIAlertController *weak=alert;[alert addAction:[UIAlertAction actionWithTitle:@"Usar Player ID"style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){Confirmed++;ConfirmedID=weak.textFields.firstObject.text;}]];[alert addAction:[UIAlertAction actionWithTitle:@"Cancelar"style:UIAlertActionStyleCancel handler:^(UIAlertAction *action){Cancelled++;}]];return alert;
}
static void EditorTests(void(^finish)(void)){
    KIDInstall();UIViewController *host=Window.rootViewController;NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;[defaults setObject:@"237724291"forKey:@"FFAssets53.ActiveUID"];
    [host presentViewController:Alert(@"Cambiar Player ID")animated:NO completion:nil];Pump(.1);Check([host.presentedViewController isKindOfClass:KIDEditor.class],@"custom ID editor not presented");KIDEditor *editor=(id)host.presentedViewController;editor.fixture=YES;[editor.view endEditing:YES];Pump(.1);Check(!editor.save.enabled,@"same ID must not duplicate query");Pass(@"same ID is disabled without extra query");
    for(NSString *bad in @[@"",@"0",@"123x",@"１２３",@"0123",@"123456789012345678901"]){editor.field.text=bad;[editor changed];Check(!editor.save.enabled,@"invalid ID accepted");}Pass(@"ASCII positive ID validation and length limit");
    editor.field.text=@"2072519031";[editor changed];Check(editor.save.enabled,@"valid ID blocked");blocked=YES;[editor submit];Check(Confirmed==0&&!editor.consumed,@"mandatory update must block ID submit");blocked=NO;[editor changed];Pass(@"mandatory update also blocks new editor actions");
    UIPasteboard.generalPasteboard.string=@" 1145001431 \n";[editor pasteID];Check([editor.field.text isEqual:@"1145001431"]&&editor.save.enabled,@"paste failed");Pass(@"explicit paste trims whitespace and validates");
    [editor.field becomeFirstResponder];Pump(.15);Check(editor.field.isFirstResponder,@"keyboard focus lost");[editor endEditing];Pump(.15);Check(!editor.field.isFirstResponder,@"keyboard toolbar Done failed");Pass(@"keyboard can open and close normally");
    editor.field.text=@"2072519031";[editor changed];[editor.view endEditing:YES];Pump(.1);
    for(NSNumber *width in @[@320,@390,@440]){
        KIDEditor *layout=KIDEditor.new;layout.fixture=YES;layout.original=Alert(@"Cambiar Player ID");[layout loadViewIfNeeded];layout.view.frame=CGRectMake(0,0,width.doubleValue,850);[layout.view setNeedsLayout];[layout.view layoutIfNeeded];
        Check(layout.card.frame.size.width<=width.doubleValue-35&&CGRectGetMinX(layout.card.frame)>=17,@"card outside safe horizontal bounds");Check(layout.field.bounds.size.width>70&&layout.save.bounds.size.height>=44,@"controls too small");
    }Pass(@"320/390/440pt responsive layout and touch targets");
    [editor.view setNeedsLayout];[editor.view layoutIfNeeded];Pump(.15);UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc]initWithBounds:editor.view.bounds];NSData *png=[renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *context){[editor.view drawViewHierarchyInRect:editor.view.bounds afterScreenUpdates:YES];}];[png writeToFile:[NSHomeDirectory()stringByAppendingPathComponent:@"Documents/player-editor-r53.png"]atomically:YES];
    [editor submit];[editor submit];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,.6*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        Check(Confirmed==1&&[ConfirmedID isEqual:@"2072519031"],@"original confirmation must run exactly once");Pass(@"original confirmation receives edited ID exactly once");
        [host presentViewController:Alert(@"Cambiar Player ID")animated:NO completion:nil];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,.15*NSEC_PER_SEC),dispatch_get_main_queue(),^{
            KIDEditor *second=(id)host.presentedViewController;[second cancel];[second cancel];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,.6*NSEC_PER_SEC),dispatch_get_main_queue(),^{
                Check(Cancelled==1&&Confirmed==1,@"cancel must preserve callback and never query");Pass(@"cancel preserves original action without confirming");
                [host presentViewController:Alert(@"Otro diálogo")animated:NO completion:nil];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,.1*NSEC_PER_SEC),dispatch_get_main_queue(),^{
                    Check([host.presentedViewController isKindOfClass:UIAlertController.class],@"unrelated alert changed");[host dismissViewControllerAnimated:NO completion:nil];Pass(@"unrelated alerts remain unchanged");[defaults removeObjectForKey:@"FFAssets53.ActiveUID"];finish();
                });
            });
        });
    });

}
@interface Delegate:UIResponder<UIApplicationDelegate>@property(nonatomic,strong)UIWindow *window;@end
@implementation Delegate
-(BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options{
    Cases=NSMutableArray.new;Window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];self.window=Window;Window.rootViewController=UIViewController.new;Window.rootViewController.view.backgroundColor=[UIColor colorWithRed:.01 green:.04 blue:.06 alpha:1];[Window makeKeyAndVisible];
    [NSTimer scheduledTimerWithTimeInterval:.2 repeats:NO block:^(NSTimer *timer){EditorTests(^{
        [NSTimer scheduledTimerWithTimeInterval:.1 repeats:NO block:^(NSTimer *next){
            TransportTests();NSDictionary *result=@{@"status":@"PASS",@"cases":Cases,@"count":@(Cases.count),@"real_network":@0,@"game_writes":@0};NSData *data=[NSJSONSerialization dataWithJSONObject:result options:0 error:nil];puts([[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding].UTF8String);puts("EXPERIENCE_R53_PASS");exit(0);
        }];
    });}];return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(Delegate.class));}}
