// Recharge storefront only. Supplier/admin credentials never enter this binary.
#import <WebKit/WebKit.h>
static const void *KAKey=&KAKey,*KAHookKey=&KAHookKey;
static IMP KAOriginalSelect;
static NSURL *KAOrigin(void){return [NSURL URLWithString:@"https://kernal-recargas.breiner14ramirez.workers.dev"];}
static NSString *KAImageData(UIImage *image){
 if(!image)return nil;
 CGFloat scale=MIN(1,512/MAX(image.size.width,image.size.height));CGSize size=CGSizeMake(MAX(1,image.size.width*scale),MAX(1,image.size.height*scale));
 UIGraphicsBeginImageContextWithOptions(size,YES,1);[image drawInRect:(CGRect){CGPointZero,size}];UIImage *copy=UIGraphicsGetImageFromCurrentImageContext();UIGraphicsEndImageContext();
 NSData *data=UIImageJPEGRepresentation(copy,.88);if(data.length>350000)return nil;
 return [@"data:image/jpeg;base64," stringByAppendingString:[data base64EncodedStringWithOptions:0]];
}
static NSDictionary *KAAccount(void){
 NSString *active=[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"];
 if(!KCValidUID(active)||![active isEqual:KDProfileUID])return @{};
 NSMutableDictionary *value=[@{@"uid":active,@"name":KDProfileName?:@"",@"region":KDProfileRegion?:@""} mutableCopy];
 if([KDProfileStats[@"level"]respondsToSelector:@selector(integerValue)])value[@"level"]=@([KDProfileStats[@"level"]integerValue]);
 NSString *avatar=KAImageData(KDProfileImages[@"AVATAR"]),*banner=KAImageData(KDProfileImages[@"BANNER"]);
 if(avatar)value[@"avatar"]=avatar;if(banner)value[@"banner"]=banner;
 return value;
}
static NSString *KAAccountJSON(void){NSData *data=[NSJSONSerialization dataWithJSONObject:KAAccount() options:0 error:nil];return [[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding]?:@"{}";}
@class KARecharge;
@interface KAProxy:NSObject<WKScriptMessageHandler>
@property(nonatomic,weak)KARecharge *target;
@end
@interface KARecharge:NSObject<WKNavigationDelegate,WKUIDelegate,WKScriptMessageHandler,NSURLSessionTaskDelegate>
@property(nonatomic,weak)UIViewController *controller;
@property(nonatomic,weak)UIView *navigation;
@property(nonatomic,strong)UIView *panel;
@property(nonatomic,strong)WKWebView *web;
@property(nonatomic,strong)WKNavigation *openingNavigation;
@property(nonatomic,strong)UILabel *status;
@property(nonatomic,strong)UIButton *retry;
@property(nonatomic,strong)KAProxy *proxy;
@property(nonatomic,strong)NSURLSession *session;
@property(nonatomic,strong)NSURLSessionTask *task;
@property(nonatomic)NSUInteger generation;
@property(nonatomic)BOOL active;
@property(nonatomic)BOOL loading;
@property(nonatomic)BOOL needsReconnect;
@property(nonatomic)BOOL webReady;
@property(nonatomic)NSUInteger renewalCount;
@property(nonatomic)CFTimeInterval renewalWindow;
@property(nonatomic)CFTimeInterval lastAttempt;
@property(nonatomic,copy)NSString *profileSignature;
@property(nonatomic)CFTimeInterval profileTick;
-(void)sendProfile;
-(void)start;
-(void)stop;
-(void)sync;
@end
@implementation KAProxy
-(void)userContentController:(WKUserContentController*)c didReceiveScriptMessage:(WKScriptMessage*)m{[self.target userContentController:c didReceiveScriptMessage:m];}
@end
@implementation KARecharge
-(void)sync{
 UIView *host=self.controller.viewIfLoaded;
 UIView *anchor=[host viewWithTag:0x46535001];
 UIView *maintenance=[host viewWithTag:0x4653B000];
 if(!self.active){self.panel.hidden=YES;return;}
 CGRect frame=maintenance?maintenance.frame:anchor.frame;
 if(frame.size.width<40||frame.size.height<60)return;
 [maintenance removeFromSuperview];
 if(!self.panel){
  self.panel=UIView.new;self.panel.tag=0x4b520028;self.panel.backgroundColor=[UIColor colorWithRed:0 green:.035 blue:.055 alpha:1];self.panel.clipsToBounds=YES;
  [host addSubview:self.panel];self.status=UILabel.new;self.status.textColor=UIColor.lightGrayColor;self.status.numberOfLines=3;self.status.textAlignment=NSTextAlignmentCenter;self.status.font=[UIFont systemFontOfSize:14];[self.panel addSubview:self.status];
  self.retry=[UIButton buttonWithType:UIButtonTypeSystem];[self.retry setTitle:@"Volver a conectar" forState:UIControlStateNormal];self.retry.tintColor=[UIColor colorWithRed:0 green:.78 blue:1 alpha:1];[self.retry addTarget:self action:@selector(retryTapped) forControlEvents:UIControlEventTouchUpInside];[self.panel addSubview:self.retry];
 }
 self.panel.frame=frame;self.panel.hidden=NO;
 self.status.frame=CGRectMake(22,MAX(30,frame.size.height*.35),frame.size.width-44,80);
 self.retry.frame=CGRectMake(40,CGRectGetMaxY(self.status.frame)+12,frame.size.width-80,44);
 self.web.frame=self.panel.bounds;
 // Navigation remains above the page, exactly as for the other existing tabs.
 [host bringSubviewToFront:self.navigation];
 [self sendProfile];
}
-(void)sendProfile{
 if(!self.web||![self.web.URL.host isEqual:KAOrigin().host]||CACurrentMediaTime()-self.profileTick<.5)return;
 self.profileTick=CACurrentMediaTime();
 NSString *signature=[NSString stringWithFormat:@"%@|%@|%@|%@|%p|%p",[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"]?:@"",KDProfileUID?:@"",KDProfileName?:@"",KDProfileStats[@"level"]?:@"",(__bridge void*)KDProfileImages[@"AVATAR"],(__bridge void*)KDProfileImages[@"BANNER"]];
 if([signature isEqual:self.profileSignature])return;self.profileSignature=signature;
 NSString *js=[@"window.kernalAccount="stringByAppendingFormat:@"%@;if(window.kernalSetAccount)window.kernalSetAccount(window.kernalAccount);",KAAccountJSON()];
 [self.web evaluateJavaScript:js completionHandler:nil];
}
-(NSURLSessionConfiguration *)sessionConfiguration{
 NSURLSessionConfiguration *cfg=NSURLSessionConfiguration.ephemeralSessionConfiguration;cfg.timeoutIntervalForRequest=15;cfg.timeoutIntervalForResource=20;return cfg;
}
-(WKWebView *)makeWebView:(WKWebViewConfiguration *)config{return [[WKWebView alloc]initWithFrame:self.panel.bounds configuration:config];}
-(void)failOpening:(NSString *)message generation:(NSUInteger)generation{
 if(self.generation!=generation)return;
 KDGEvent(@"recargas.result",@"error",@{@"cause_code":[message containsString:@"tardó"]?@"WEB_OPEN_TIMEOUT":@"WEB_NOT_READY",@"outcome":@"failed",@"duration_ms":@((long long)((CACurrentMediaTime()-self.lastAttempt)*1000))});
 self.generation++;[self.task cancel];self.task=nil;[self.web stopLoading];self.loading=NO;self.needsReconnect=YES;
 self.status.text=message;self.status.hidden=NO;self.retry.hidden=NO;
}
-(NSTimeInterval)openingTimeout{return 45;}
-(void)armOpeningDeadline:(NSUInteger)generation{
 __weak typeof(self) weak=self;
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)([self openingTimeout]*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
  KARecharge *strong=weak;if(strong&&strong.loading&&strong.generation==generation)
   [strong failOpening:@"La conexión tardó demasiado. Vuelve a conectar; no se repetirá ningún pedido." generation:generation];
 });
}
-(void)suspend{
 self.active=NO;
 if(self.loading){self.generation++;[self.task cancel];self.task=nil;[self.web stopLoading];self.loading=NO;self.needsReconnect=YES;}
 [self sync];
}
-(void)retryTapped{if(!self.loading)[self start];}
-(void)stop{
 KDGDetachWebDiagnostics(self.web);self.generation++;[self.task cancel];self.task=nil;[self.session invalidateAndCancel];self.session=nil;
 [self.web.configuration.userContentController removeScriptMessageHandlerForName:@"kernalRecarga"];[self.web stopLoading];[self.web removeFromSuperview];self.web=nil;self.proxy=nil;
 self.loading=NO;self.active=NO;self.needsReconnect=NO;self.webReady=NO;self.panel.hidden=YES;
}
-(void)dealloc{[self stop];}
-(void)start{
 if(!self.active||!self.controller.viewIfLoaded.window||self.loading||KernalAppUpdateAccessBlocked())return;
 KDGEvent(@"recargas.open",@"info",@{@"phase":@"start"});
 self.loading=YES;self.needsReconnect=NO;self.webReady=NO;self.lastAttempt=CACurrentMediaTime();self.generation++;NSUInteger generation=self.generation;
 [self armOpeningDeadline:generation];[self sync];self.status.hidden=NO;self.retry.hidden=YES;self.status.text=@"Conectando Recarga…";
 NSString *key=KCEnteredLicense,*fingerprint=KCFingerprint();
 if(!key.length||!fingerprint.length){self.status.text=@"Vuelve a iniciar sesión en KERNAL para abrir Recarga.";self.loading=NO;self.retry.hidden=NO;return;}
 NSURLSessionConfiguration *cfg=[self sessionConfiguration];
 [self.session invalidateAndCancel];self.session=[NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:nil];
 NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"/v1/session" relativeToURL:KAOrigin()]];request.HTTPMethod=@"POST";[request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
 request.HTTPBody=[NSJSONSerialization dataWithJSONObject:@{@"key":key,@"fingerprint":fingerprint} options:0 error:nil];
 NSTimeInterval diagnosticAttempt=self.lastAttempt;__weak typeof(self) weak=self;
 self.task=[self.session dataTaskWithRequest:request completionHandler:^(NSData *data,NSURLResponse *response,NSError *error){
  NSHTTPURLResponse *http=[response isKindOfClass:NSHTTPURLResponse.class]?(id)response:nil;
  KDGNetworkResultNamed(@"recargas",@"recargas.session",error,http.statusCode,data.length,CACurrentMediaTime()-diagnosticAttempt,nil);
  NSArray *cookies=[NSHTTPCookie cookiesWithResponseHeaderFields:http.allHeaderFields?:@{} forURL:KAOrigin()];NSHTTPCookie *cookie;
  for(NSHTTPCookie *c in cookies)if([c.name isEqual:@"__Host-kr_session"]&&c.secure&&[c.path isEqual:@"/"]&&[c.domain isEqual:KAOrigin().host])cookie=c;
  dispatch_async(dispatch_get_main_queue(),^{
   KARecharge *self=weak;if(!self||self.generation!=generation||!self.active)return;self.task=nil;
   if(error||http.statusCode!=200||!cookie||![http.URL.host isEqual:KAOrigin().host]||![http.URL.scheme isEqual:@"https"]){KDGNetworkResultNamed(@"recargas",@"recargas.session",error,http.statusCode,data.length,CACurrentMediaTime()-self.lastAttempt,!cookie?@"SESSION_COOKIE_MISSING":@"UNTRUSTED_REDIRECT");self.status.text=http.statusCode==401?@"La licencia no permite abrir Recarga.":@"No se pudo conectar Recarga. Puedes volver a intentarlo.";self.retry.hidden=NO;self.loading=NO;self.needsReconnect=YES;return;}
   // Renew in the same web view: sessionStorage keeps any uncertain receipt.
   if(self.web){WKWebView *current=self.web;[current.configuration.websiteDataStore.httpCookieStore setCookie:cookie completionHandler:^{dispatch_async(dispatch_get_main_queue(),^{if(self.active&&self.generation==generation&&self.web==current)self.openingNavigation=[current reload];});}];return;}
   WKWebViewConfiguration *config=WKWebViewConfiguration.new;config.websiteDataStore=WKWebsiteDataStore.nonPersistentDataStore;
   NSString *accountJS=[@"window.kernalAccount="stringByAppendingFormat:@"%@;",KAAccountJSON()];
   [config.userContentController addUserScript:[[WKUserScript alloc]initWithSource:accountJS injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];
   self.proxy=KAProxy.new;self.proxy.target=self;[config.userContentController addScriptMessageHandler:self.proxy name:@"kernalRecarga"];
   NSString *uid=[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"];
   if(KCValidUID(uid)){NSData *json=[NSJSONSerialization dataWithJSONObject:@[uid] options:0 error:nil];NSString *v=[[NSString alloc]initWithData:json encoding:NSUTF8StringEncoding];v=[v substringWithRange:NSMakeRange(1,v.length-2)];
    [config.userContentController addUserScript:[[WKUserScript alloc]initWithSource:[@"window.kernalPlayerID=" stringByAppendingFormat:@"%@;",v] injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];}
   [self.web.configuration.userContentController removeScriptMessageHandlerForName:@"kernalRecarga"];[self.web removeFromSuperview];
   WKWebView *web=[self makeWebView:config];web.navigationDelegate=self;web.UIDelegate=self;web.opaque=NO;web.backgroundColor=self.panel.backgroundColor;web.scrollView.backgroundColor=self.panel.backgroundColor;self.web=web;KDGAttachWebDiagnostics(web);[self.panel insertSubview:web atIndex:0];
   [config.websiteDataStore.httpCookieStore setCookie:cookie completionHandler:^{dispatch_async(dispatch_get_main_queue(),^{if(self.active&&self.generation==generation&&self.web==web)self.openingNavigation=[web loadRequest:[NSURLRequest requestWithURL:KAOrigin()]];});}];
  });
 }];[self.task resume];
}
-(void)URLSession:(NSURLSession*)session task:(NSURLSessionTask*)task didFinishCollectingMetrics:(NSURLSessionTaskMetrics*)metrics{KDGRecordMetrics(task,metrics,@"recargas");}
-(void)URLSession:(NSURLSession*)session task:(NSURLSessionTask*)task willPerformHTTPRedirection:(NSHTTPURLResponse*)response newRequest:(NSURLRequest*)request completionHandler:(void(^)(NSURLRequest*))completion{KDGEvent(@"network.redirect",@"warning",@{@"area":@"recargas",@"status":@(response.statusCode),@"cause_code":@"UNTRUSTED_REDIRECT"});completion(nil);}
-(void)webView:(WKWebView*)web didFinishNavigation:(WKNavigation*)n{
 if(web==self.web)KDGEvent(@"recargas.navigation",@"info",@{@"phase":@"finish"});
 if(web!=self.web||!self.loading||(self.openingNavigation&&n!=self.openingNavigation))return;
 NSUInteger generation=self.generation;__weak typeof(self) weak=self;
 [web evaluateJavaScript:@"typeof window.kernalSetAccount==='function'&&!!document.getElementById('products')" completionHandler:^(id ready,NSError *error){dispatch_async(dispatch_get_main_queue(),^{
  KARecharge *strong=weak;if(!strong||strong.generation!=generation||strong.web!=web||!strong.loading)return;
  if(error||![ready isEqual:@YES]){[strong failOpening:@"La página no terminó de cargar. Vuelve a conectar." generation:generation];return;}
  strong.loading=NO;strong.webReady=YES;strong.needsReconnect=NO;strong.status.hidden=YES;strong.retry.hidden=YES;strong.profileSignature=nil;strong.profileTick=0;[strong sendProfile];
 });}];
}
-(void)webView:(WKWebView*)web didFailNavigation:(WKNavigation*)n withError:(NSError*)error{
 if(web==self.web&&(!self.openingNavigation||n==self.openingNavigation)&&error.code!=NSURLErrorCancelled)[self failOpening:@"Se interrumpió la página. Vuelve a conectar y revisa Mis pedidos." generation:self.generation];
}
-(void)webViewWebContentProcessDidTerminate:(WKWebView*)web{
 if(web==self.web)[self failOpening:@"Recarga se cerró por falta de recursos. Reconecta y revisa Mis pedidos antes de comprar." generation:self.generation];
}
-(void)webView:(WKWebView*)web decidePolicyForNavigationResponse:(WKNavigationResponse*)response decisionHandler:(void(^)(WKNavigationResponsePolicy))done{
 NSHTTPURLResponse *http=[response.response isKindOfClass:NSHTTPURLResponse.class]?(id)response.response:nil;
 BOOL valid=web==self.web&&[http.URL.host isEqual:KAOrigin().host]&&[http.URL.scheme isEqual:@"https"]&&http.statusCode==200;
 if(response.forMainFrame&&!valid){[self failOpening:@"El servicio de Recarga no respondió correctamente. Vuelve a conectar." generation:self.generation];done(WKNavigationResponsePolicyCancel);return;}
 done(WKNavigationResponsePolicyAllow);
}
-(void)webView:(WKWebView*)web didFailProvisionalNavigation:(WKNavigation*)n withError:(NSError*)error{if(web==self.web&&(!self.openingNavigation||n==self.openingNavigation)&&error.code!=NSURLErrorCancelled)[self failOpening:@"No se pudo abrir Recarga. Vuelve a conectar." generation:self.generation];}
-(void)webView:(WKWebView*)web decidePolicyForNavigationAction:(WKNavigationAction*)action decisionHandler:(void(^)(WKNavigationActionPolicy))done{
 NSURL *url=action.request.URL;BOOL valid=[url.scheme isEqual:@"https"]&&[url.host isEqual:KAOrigin().host]&&(!url.port||url.port.integerValue==443);done(valid?WKNavigationActionPolicyAllow:WKNavigationActionPolicyCancel);
}
-(void)userContentController:(WKUserContentController*)c didReceiveScriptMessage:(WKScriptMessage*)message{
 if(message.webView!=self.web||!message.frameInfo.isMainFrame||![message.frameInfo.request.URL.host isEqual:KAOrigin().host]||![message.body isKindOfClass:NSDictionary.class])return;
 if([message.body[@"kind"]isEqual:@"sessionExpired"]){self.needsReconnect=YES;if(!self.active||self.loading)return;
  CFTimeInterval now=CACurrentMediaTime();if(now-self.renewalWindow>60){self.renewalWindow=now;self.renewalCount=0;}
  if(self.renewalCount>=2){[self failOpening:@"La sesión no pudo renovarse. Vuelve a conectar o inicia sesión de nuevo." generation:self.generation];return;}
  self.renewalCount++;[self start];
 }
}
-(void)webView:(WKWebView*)web runJavaScriptConfirmPanelWithMessage:(NSString*)message initiatedByFrame:(WKFrameInfo*)frame completionHandler:(void(^)(BOOL))done{
 if(web!=self.web||![frame.request.URL.host isEqual:KAOrigin().host]||!self.active||self.controller.presentedViewController){done(NO);return;}
 UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"Confirmar recarga" message:[message substringToIndex:MIN(message.length,500)] preferredStyle:UIAlertControllerStyleAlert];
 [alert addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:^(UIAlertAction *a){done(NO);}]];
 [alert addAction:[UIAlertAction actionWithTitle:@"Confirmar" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a){done(self.active&&web==self.web);}]];
 [self.controller presentViewController:alert animated:YES completion:nil];
}
@end
static void KASelected(id navigation,SEL selector,id sender){
 if(KAOriginalSelect)((void(*)(id,SEL,id))KAOriginalSelect)(navigation,selector,sender);
 UIView *host=[navigation superview];KARecharge *coordinator=objc_getAssociatedObject(host,KAKey);NSInteger tag=[sender respondsToSelector:@selector(tag)]?[sender tag]:0;
 if(tag>=0x46535010&&tag<=0x46535014&&sender==[navigation viewWithTag:tag]&&[sender isKindOfClass:UIButton.class]&&[(UIButton*)sender isSelected]){
  BOOL active=tag==0x46535013;
  if(!active){[coordinator suspend];}
  else{coordinator.active=YES;[coordinator sync];if((!coordinator.web||coordinator.needsReconnect)&&!coordinator.loading)[coordinator start];}
 }
}
static void KAInstall(UIViewController *controller,UIView *navigation){
 UIButton *tab=(UIButton*)[navigation viewWithTag:0x46535013];
 if(![tab isKindOfClass:UIButton.class])return;
 for(NSNumber *number in @[@(UIControlStateNormal),@(UIControlStateHighlighted),@(UIControlStateDisabled),@(UIControlStateSelected)]){UIControlState state=number.unsignedIntegerValue;if([[tab titleForState:state] containsString:@"HOLO"])[tab setTitle:@"RECARGA" forState:state];}
 for(UIView *child in tab.subviews)if([child isKindOfClass:UILabel.class]&&[((UILabel*)child).text containsString:@"HOLO"])((UILabel*)child).text=@"RECARGA";
 tab.accessibilityLabel=@"Recarga";
 KARecharge *coordinator=objc_getAssociatedObject(controller.view,KAKey);
 if(!coordinator){coordinator=KARecharge.new;coordinator.controller=controller;coordinator.navigation=navigation;objc_setAssociatedObject(controller.view,KAKey,coordinator,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
 Class cls=navigation.class;
 if(!objc_getAssociatedObject(cls,KAHookKey)){
  SEL select=NSSelectorFromString(@"ffStage2Select:");Method m=class_getInstanceMethod(cls,select);
  if(m&&method_getNumberOfArguments(m)==3){KAOriginalSelect=method_getImplementation(m);if(!class_addMethod(cls,select,(IMP)KASelected,method_getTypeEncoding(m)))KAOriginalSelect=method_setImplementation(class_getInstanceMethod(cls,select),(IMP)KASelected);objc_setAssociatedObject(cls,KAHookKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
 }
 [coordinator sync];
}
static void KALogout(UIView *host){KARecharge *c=objc_getAssociatedObject(host,KAKey);[c stop];}
