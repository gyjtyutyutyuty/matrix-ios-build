// Recharge storefront only. Supplier/admin credentials never enter this binary.
#import <WebKit/WebKit.h>
static const void *KAKey=&KAKey,*KAHookKey=&KAHookKey;
static IMP KAOriginalSelect;
static NSURL *KAOrigin(void){return [NSURL URLWithString:@"https://kernal-recargas.breiner14ramirez.workers.dev"];}
@class KARecharge;
@interface KAProxy:NSObject<WKScriptMessageHandler>
@property(nonatomic,weak)KARecharge *target;
@end
@interface KARecharge:NSObject<WKNavigationDelegate,WKUIDelegate,WKScriptMessageHandler,NSURLSessionTaskDelegate>
@property(nonatomic,weak)UIViewController *controller;
@property(nonatomic,weak)UIView *navigation;
@property(nonatomic,strong)UIView *panel;
@property(nonatomic,strong)WKWebView *web;
@property(nonatomic,strong)UILabel *status;
@property(nonatomic,strong)UIButton *retry;
@property(nonatomic,strong)KAProxy *proxy;
@property(nonatomic,strong)NSURLSession *session;
@property(nonatomic,strong)NSURLSessionTask *task;
@property(nonatomic)NSUInteger generation;
@property(nonatomic)BOOL active;
@property(nonatomic)BOOL loading;
@property(nonatomic)CFTimeInterval lastAttempt;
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
}
-(void)retryTapped{if(!self.loading)[self start];}
-(void)stop{
 self.generation++;[self.task cancel];self.task=nil;[self.session invalidateAndCancel];self.session=nil;
 [self.web.configuration.userContentController removeScriptMessageHandlerForName:@"kernalRecarga"];[self.web stopLoading];[self.web removeFromSuperview];self.web=nil;self.proxy=nil;
 self.loading=NO;self.active=NO;self.panel.hidden=YES;
}
-(void)dealloc{[self stop];}
-(void)start{
 if(!self.active||!self.controller.viewIfLoaded.window||self.loading)return;
 self.loading=YES;self.lastAttempt=CACurrentMediaTime();self.generation++;NSUInteger generation=self.generation;
 [self sync];self.status.hidden=NO;self.retry.hidden=YES;self.status.text=@"Conectando Recarga…";
 NSString *key=KCEnteredLicense,*fingerprint=KCFingerprint();
 if(!key.length||!fingerprint.length){self.status.text=@"Vuelve a iniciar sesión en KERNAL para abrir Recarga.";self.loading=NO;self.retry.hidden=NO;return;}
 NSURLSessionConfiguration *cfg=NSURLSessionConfiguration.ephemeralSessionConfiguration;cfg.timeoutIntervalForRequest=25;cfg.timeoutIntervalForResource=35;
 [self.session invalidateAndCancel];self.session=[NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:nil];
 NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"/v1/session" relativeToURL:KAOrigin()]];request.HTTPMethod=@"POST";[request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
 request.HTTPBody=[NSJSONSerialization dataWithJSONObject:@{@"key":key,@"fingerprint":fingerprint} options:0 error:nil];
 __weak typeof(self) weak=self;
 self.task=[self.session dataTaskWithRequest:request completionHandler:^(NSData *data,NSURLResponse *response,NSError *error){
  NSHTTPURLResponse *http=(NSHTTPURLResponse*)response;
  NSArray *cookies=[NSHTTPCookie cookiesWithResponseHeaderFields:http.allHeaderFields?:@{} forURL:KAOrigin()];NSHTTPCookie *cookie;
  for(NSHTTPCookie *c in cookies)if([c.name isEqual:@"__Host-kr_session"]&&c.secure)cookie=c;
  dispatch_async(dispatch_get_main_queue(),^{
   KARecharge *self=weak;if(!self||self.generation!=generation||!self.active)return;self.loading=NO;self.task=nil;
   if(error||http.statusCode!=200||!cookie){self.status.text=http.statusCode==401?@"La licencia no permite abrir Recarga.":@"No se pudo conectar Recarga. Puedes volver a intentarlo.";self.retry.hidden=NO;return;}
   // Renew in the same web view: sessionStorage keeps any uncertain receipt.
   if(self.web){WKWebView *current=self.web;[current.configuration.websiteDataStore.httpCookieStore setCookie:cookie completionHandler:^{dispatch_async(dispatch_get_main_queue(),^{if(self.active&&self.generation==generation&&self.web==current)[current reload];});}];return;}
   WKWebViewConfiguration *config=WKWebViewConfiguration.new;config.websiteDataStore=WKWebsiteDataStore.nonPersistentDataStore;
   self.proxy=KAProxy.new;self.proxy.target=self;[config.userContentController addScriptMessageHandler:self.proxy name:@"kernalRecarga"];
   NSString *uid=[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"];
   if(KCValidUID(uid)){NSData *json=[NSJSONSerialization dataWithJSONObject:@[uid] options:0 error:nil];NSString *v=[[NSString alloc]initWithData:json encoding:NSUTF8StringEncoding];v=[v substringWithRange:NSMakeRange(1,v.length-2)];
    [config.userContentController addUserScript:[[WKUserScript alloc]initWithSource:[@"window.kernalPlayerID=" stringByAppendingFormat:@"%@;",v] injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];}
   [self.web.configuration.userContentController removeScriptMessageHandlerForName:@"kernalRecarga"];[self.web removeFromSuperview];
   WKWebView *web=[[WKWebView alloc]initWithFrame:self.panel.bounds configuration:config];web.navigationDelegate=self;web.UIDelegate=self;web.opaque=NO;web.backgroundColor=self.panel.backgroundColor;web.scrollView.backgroundColor=self.panel.backgroundColor;self.web=web;[self.panel insertSubview:web atIndex:0];
   [config.websiteDataStore.httpCookieStore setCookie:cookie completionHandler:^{dispatch_async(dispatch_get_main_queue(),^{if(self.active&&self.generation==generation&&self.web==web)[web loadRequest:[NSURLRequest requestWithURL:KAOrigin()]];});}];
  });
 }];[self.task resume];
}
-(void)URLSession:(NSURLSession*)session task:(NSURLSessionTask*)task willPerformHTTPRedirection:(NSHTTPURLResponse*)response newRequest:(NSURLRequest*)request completionHandler:(void(^)(NSURLRequest*))completion{completion(nil);}
-(void)webView:(WKWebView*)web didFinishNavigation:(WKNavigation*)n{if(web==self.web){self.status.hidden=YES;self.retry.hidden=YES;}}
-(void)webView:(WKWebView*)web didFailProvisionalNavigation:(WKNavigation*)n withError:(NSError*)error{if(web==self.web){self.status.hidden=NO;self.retry.hidden=NO;self.status.text=@"No se pudo abrir Recarga. Vuelve a conectar.";}}
-(void)webView:(WKWebView*)web decidePolicyForNavigationAction:(WKNavigationAction*)action decisionHandler:(void(^)(WKNavigationActionPolicy))done{
 NSURL *url=action.request.URL;BOOL valid=[url.scheme isEqual:@"https"]&&[url.host isEqual:KAOrigin().host]&&(!url.port||url.port.integerValue==443);done(valid?WKNavigationActionPolicyAllow:WKNavigationActionPolicyCancel);
}
-(void)userContentController:(WKUserContentController*)c didReceiveScriptMessage:(WKScriptMessage*)message{
 if(message.webView!=self.web||!message.frameInfo.isMainFrame||![message.frameInfo.request.URL.host isEqual:KAOrigin().host]||![message.body isKindOfClass:NSDictionary.class])return;
 if([message.body[@"kind"]isEqual:@"sessionExpired"]&&self.active&&!self.loading&&CACurrentMediaTime()-self.lastAttempt>30)[self start];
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
  if(!active){coordinator.active=NO;[coordinator sync];}
  else{coordinator.active=YES;[coordinator sync];if(!coordinator.web&&!coordinator.loading)[coordinator start];}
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
