// iOS 26 visual bridge. The existing Keygen login and Character3DView remain
// authoritative. Only the last validated presentation is persisted locally.
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <Security/Security.h>
#import <QuartzCore/QuartzCore.h>
#import <SceneKit/SceneKit.h>
#import <CommonCrypto/CommonDigest.h>
#import <objc/message.h>
#import <objc/runtime.h>

static NSString *KCEnteredLicense;
static IMP KCOriginalLogin;
static IMP KCOriginalAction;
static const void *KCCoordinatorKey = &KCCoordinatorKey;
static const void *KCHookedNavKey = &KCHookedNavKey;

static NSURL *KCOrigin(void) {
    static NSURL *url;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        const unsigned char encrypted[] = {232,47,189,161,246,12,141,134,242,58,62,108,64,44,2,18,98,182,61,57,224,87,252,57,235,70,107,238,245,18,160,208,42,64,42,189,90,81,219,137,187,102,1,224,214,187,16,7,56,50,19,83,16,231,196,101,212,252,97,205,211,37};
        const unsigned char pad[] = {14,136,207,130,65,124,235,169,215,150,220,154,183,112,122,168,77,47,237,164,127,150,72,50,212,83,75,94,147,20,96,76,163,194,50,196,137,2,153,161,98,85,135,77,97,84,153,181,24,60,18,104,35,140,118,96,114,20,90,177,158,68};
        const unsigned char positions[] = {41,22,45,8,49,25,54,7,17,20,2,27,44,14,21,38,19,36,39,59,52,40,48,12,35,61,32,34,4,23,46,1,6,30,33,3,43,11,57,60,51,58,28,13,5,18,24,31,16,29,55,47,37,53,50,15,42,9,10,56,0,26};
        char decoded[sizeof(pad)+1];
        for (NSUInteger i=0;i<sizeof(pad);i++) decoded[i] = (char)(encrypted[positions[i]]^pad[i]);
        decoded[sizeof(pad)] = 0;
        url = [NSURL URLWithString:[NSString stringWithUTF8String:decoded]];
        memset(decoded,0,sizeof(decoded));
    });
    return url;
}

static BOOL KCValidUID(NSString *uid) {
    if (![uid isKindOfClass:NSString.class] || uid.length<1 || uid.length>20) return NO;
    NSCharacterSet *bad = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
    return [uid rangeOfCharacterFromSet:bad].location==NSNotFound && uid.longLongValue>0;
}

// A partial result can still contain a complete, renderable GLB. Do not use
// the server's completeness hint as a gate; SHA-256, native parsing, and the
// SceneKit install remain the acceptance checks.
static BOOL KCModelEventHasManifest(NSDictionary *event) {
    if (![event isKindOfClass:NSDictionary.class] ||
        ![event[@"pieces"] respondsToSelector:@selector(integerValue)] ||
        [event[@"pieces"] integerValue] < 1 ||
        ![event[@"url"] isKindOfClass:NSString.class] ||
        ![event[@"sha256"] isKindOfClass:NSString.class]) return NO;
    NSString *path=event[@"url"], *sha=event[@"sha256"];
    NSRegularExpression *modelPath=[NSRegularExpression regularExpressionWithPattern:@"^/v1/characters/[A-Za-z0-9_-]{32}/model\\.glb$" options:0 error:nil];
    NSRegularExpression *digest=[NSRegularExpression regularExpressionWithPattern:@"^[0-9a-f]{64}$" options:0 error:nil];
    return path.length<=160 && sha.length==64 &&
        [modelPath numberOfMatchesInString:path options:0 range:NSMakeRange(0,path.length)]==1 &&
        [digest numberOfMatchesInString:sha options:0 range:NSMakeRange(0,sha.length)]==1;
}

static NSString *KCFingerprint(void) {
    NSDictionary *query=@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService:@"com.kernal.ios.license",
        (__bridge id)kSecAttrAccount:@"KERNAL_DEVICE_ID",
        (__bridge id)kSecReturnData:@YES};
    CFTypeRef value=NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)query,&value)!=errSecSuccess || !value) return nil;
    NSData *data=CFBridgingRelease(value);
    NSString *fingerprint=[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    return fingerprint.length==36 ? fingerprint : nil;
}
#import "KernalCharacterCache-r27.m"

static void KCHandleLogin(id controller,SEL selector) {
    id field=[controller respondsToSelector:NSSelectorFromString(@"keyField")]
        ? ((id(*)(id,SEL))objc_msgSend)(controller,NSSelectorFromString(@"keyField")) : nil;
    NSString *entered=[field respondsToSelector:@selector(text)] ? [field text] : nil;
    KCEnteredLicense=entered.length<=256 ? [entered copy] : nil;
    if (KCOriginalLogin) ((void(*)(id,SEL))KCOriginalLogin)(controller,selector);
}

@class KCCharacter;
@interface KCMessageProxy : NSObject <WKScriptMessageHandler>
@property(nonatomic,weak) KCCharacter *target;
@end

@interface KCCharacter : NSObject <WKNavigationDelegate,WKScriptMessageHandler>
@property(nonatomic,weak) UIViewController *controller;
@property(nonatomic,weak) UIView *character;
@property(nonatomic,strong) WKWebView *web;
@property(nonatomic,strong) UILabel *status;
@property(nonatomic,strong) NSURLSession *session;
@property(nonatomic,strong) NSURLSessionTask *task;
@property(nonatomic,strong) NSURLSessionTask *modelTask;
@property(nonatomic,strong) NSHTTPCookie *cookie;
@property(nonatomic,copy) NSString *uid;
@property(nonatomic) NSUInteger generation;
@property(nonatomic) BOOL started;
@property(nonatomic) CFTimeInterval retryAfter;
@property(nonatomic,strong) KCMessageProxy *proxy;
@property(nonatomic,strong) SCNNode *generatedNode;
@property(nonatomic,strong) NSArray<SCNNode *> *originalNodes;
@property(nonatomic) BOOL receivedProfile;
@property(nonatomic) BOOL receivedModel;
@property(nonatomic,copy) NSString *cacheOwner;
@property(nonatomic,copy) NSString *cacheLicense;
@property(nonatomic,strong) NSDictionary *pendingProfile;
@property(nonatomic,strong) NSMutableDictionary *pendingImages;
@property(nonatomic,strong) NSDictionary *savedProfile;
@property(nonatomic,strong) NSMutableDictionary *savedImages;
@property(nonatomic,strong) NSData *validatedModelData;
@property(nonatomic,copy) NSString *validatedModelHash;
@property(nonatomic) BOOL cacheReady;
- (void)startForUID:(NSString *)uid;
- (void)stop;
- (void)syncLayout;
- (void)prepareViewerWithCookie:(NSHTTPCookie *)cookie generation:(NSUInteger)generation;
- (NSString *)jsonString:(NSString *)value;
- (void)acceptReadyForUID:(NSString *)uid pieces:(NSInteger)pieces url:(NSString *)url sha256:(NSString *)sha256;
- (BOOL)installNativeModel:(SCNNode *)model;
- (void)setStatusText:(NSString *)text;
- (void)loadClothing:(NSDictionary *)slots forUID:(NSString *)uid;
- (void)scheduleRetryForUID:(NSString *)uid generation:(NSUInteger)generation;
- (void)cancelNetwork;
- (void)restoreCachedForUID:(NSString *)uid generation:(NSUInteger)generation;
- (void)saveCachedPresentation;
@end

@implementation KCMessageProxy
- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
    [self.target userContentController:controller didReceiveScriptMessage:message];
}
@end

@implementation KCCharacter
- (instancetype)init {
    if ((self=[super init])) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(defaultsChanged:)
            name:NSUserDefaultsDidChangeNotification object:nil];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; [self stop]; }
- (void)defaultsChanged:(NSNotification *)notification {
    (void)notification;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (KCValidUID([NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.PendingUID"])) return;
        NSString *uid=[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"];
        if (KCValidUID(uid) && ![uid isEqualToString:self.uid]) [self startForUID:uid];
    });
}
- (void)syncLayout {
    if (!self.character.superview) return;
    if (!self.status) {
        UILabel *label=UILabel.new;
        label.font=[UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
        label.textColor=UIColor.whiteColor;
        label.backgroundColor=[UIColor colorWithWhite:0 alpha:.72];
        label.textAlignment=NSTextAlignmentCenter;
        label.numberOfLines=2;
        label.layer.cornerRadius=7;label.clipsToBounds=YES;
        label.accessibilityIdentifier=@"kernal.character.status";
        self.status=label;
        [self.character.superview addSubview:label];
    }
    self.status.frame=CGRectMake(CGRectGetMinX(self.character.frame)+4,
        CGRectGetMaxY(self.character.frame)-30,MAX(0,self.character.frame.size.width-8),28);
    [self.character.superview bringSubviewToFront:self.status];
    if (!self.web) return;
    if (self.web.superview!=self.character.superview)
        [self.character.superview insertSubview:self.web belowSubview:self.character];
    if (!CGRectEqualToRect(self.web.frame,self.character.frame)) self.web.frame=self.character.frame;
    [self.character.superview bringSubviewToFront:self.status];
}
- (void)setStatusText:(NSString *)text {
    [self syncLayout];
    BOOL backgroundUpdate = !text.length ||
        [text localizedCaseInsensitiveContainsString:@"consultando"] ||
        [text localizedCaseInsensitiveContainsString:@"validando licencia"] ||
        [text localizedCaseInsensitiveContainsString:@"preparando personaje"] ||
        [text localizedCaseInsensitiveContainsString:@"esperando confirmación"] ||
        [text localizedCaseInsensitiveContainsString:@"introduce tu player id"];
    if (backgroundUpdate) {
        self.status.text=nil;
        self.status.hidden=YES;
        return;
    }
    self.status.text=text;
    self.status.hidden=!text.length;
}
- (void)cancelNetwork {
    self.generation++;
    [self.task cancel]; self.task=nil;
    [self.modelTask cancel]; self.modelTask=nil;
    [self.session invalidateAndCancel]; self.session=nil;
    self.cookie=nil;
    self.receivedProfile=NO;self.receivedModel=NO;
    [self.web.configuration.userContentController removeScriptMessageHandlerForName:@"kernalCharacter"];
    [self.web stopLoading]; [self.web removeFromSuperview]; self.web=nil;
    self.proxy=nil;
    self.started=NO;
    self.retryAfter=0;
}
- (void)stop {
    [self cancelNetwork];
    [self.generatedNode removeFromParentNode];self.generatedNode=nil;
    id root=[self.character respondsToSelector:NSSelectorFromString(@"characterRootNode")]
        ? ((id(*)(id,SEL))objc_msgSend)(self.character,NSSelectorFromString(@"characterRootNode")) : nil;
    if([root isKindOfClass:SCNNode.class])for(SCNNode *node in self.originalNodes)
        if(!node.parentNode)[root addChildNode:node];
    self.originalNodes=nil;
    self.validatedModelData=nil;self.validatedModelHash=nil;self.savedProfile=nil;self.savedImages=nil;
    self.pendingProfile=nil;self.pendingImages=nil;self.cacheReady=NO;
    self.character.hidden=NO;
    self.started=NO;
    self.retryAfter=0;
}
- (void)startForUID:(NSString *)uid {
    if (!KCValidUID(uid) || !self.controller.viewIfLoaded.window || !self.character.window) return;
    if (self.started && [self.uid isEqualToString:uid]) return;
    if ([self.uid isEqualToString:uid] && CACurrentMediaTime()<self.retryAfter) return;
    BOOL keepModel=[self.uid isEqualToString:uid]&&self.generatedNode!=nil;
    if(keepModel)[self cancelNetwork];else [self stop];
    self.uid=[uid copy]; self.started=YES;
    self.pendingProfile=nil;self.pendingImages=NSMutableDictionary.new;self.cacheReady=NO;
    NSString *key=KCEnteredLicense, *fingerprint=KCFingerprint();
    self.cacheOwner=KCCDigest([fingerprint dataUsingEncoding:NSUTF8StringEncoding]);
    self.cacheLicense=key.length?KCCDigest([[fingerprint stringByAppendingFormat:@"|%@",key] dataUsingEncoding:NSUTF8StringEncoding]):nil;
    KHUBind(self.controller.view,self.cacheOwner,self.cacheLicense,@"US",uid);
    if(!keepModel&&self.cacheOwner.length)[self restoreCachedForUID:uid generation:self.generation];
    if (!key.length || !fingerprint.length) {
        self.started=NO;self.retryAfter=CACurrentMediaTime()+15;
        if(!keepModel)[self setStatusText:!key.length?@"No se capturó la licencia de KERNAL":@"Sin identificador de licencia del iPhone"];
        return;
    }
    NSURL *endpoint=[NSURL URLWithString:@"v1/kernal/session" relativeToURL:KCOrigin()];
    if (!endpoint) {self.started=NO;[self setStatusText:@"No se pudo abrir el generador"];return;}
    NSDictionary *payload=@{@"key":key,@"fingerprint":fingerprint};
    NSData *body=[NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    if (!body || body.length>1024) {self.started=NO;[self setStatusText:@"No se pudo preparar la sesión"];return;}
    [self setStatusText:[NSString stringWithFormat:@"ID %@ · validando licencia",uid]];
    NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:endpoint cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    request.HTTPMethod=@"POST"; request.HTTPBody=body;
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    NSURLSessionConfiguration *config=NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.HTTPShouldSetCookies=NO; config.timeoutIntervalForRequest=15; config.timeoutIntervalForResource=20;
    self.session=[NSURLSession sessionWithConfiguration:config];
    NSUInteger generation=self.generation;
    __weak typeof(self) weakSelf=self;
    self.task=[self.session dataTaskWithRequest:request completionHandler:^(NSData *data,NSURLResponse *response,NSError *error) {
        (void)data;
        dispatch_async(dispatch_get_main_queue(), ^{
            KCCharacter *self=weakSelf;
            if (!self || generation!=self.generation || ![self.uid isEqualToString:uid]) return;
            NSHTTPURLResponse *http=[response isKindOfClass:NSHTTPURLResponse.class] ? (id)response : nil;
            if (error || http.statusCode!=200) {
                self.started=NO;self.retryAfter=CACurrentMediaTime()+20;
                [self setStatusText:error?@"Sin conexión con el generador":
                    [NSString stringWithFormat:@"Generador: acceso no autorizado (%ld)",(long)http.statusCode]];
                [self scheduleRetryForUID:uid generation:generation];
                return;
            }
            NSArray<NSHTTPCookie *> *cookies=[NSHTTPCookie cookiesWithResponseHeaderFields:http.allHeaderFields forURL:KCOrigin()];
            NSHTTPCookie *cookie=nil;
            for (NSHTTPCookie *candidate in cookies) if ([candidate.name isEqualToString:@"__Host-avatar_session"] && candidate.isSecure) cookie=candidate;
            if (!cookie || !self.character.superview || !self.controller.viewIfLoaded.window) {
                self.started=NO;self.retryAfter=CACurrentMediaTime()+20;
                [self setStatusText:@"No se recibió la sesión privada"];
                [self scheduleRetryForUID:uid generation:generation];return;
            }
            self.cookie=cookie;
            [self setStatusText:[NSString stringWithFormat:@"ID %@ · consultando prendas",uid]];
            [self prepareViewerWithCookie:cookie generation:generation];
        });
    }];
    [self.task resume];
}
- (void)prepareViewerWithCookie:(NSHTTPCookie *)cookie generation:(NSUInteger)generation {
    WKWebViewConfiguration *config=WKWebViewConfiguration.new;
    config.websiteDataStore=WKWebsiteDataStore.nonPersistentDataStore;
    WKUserContentController *scripts=WKUserContentController.new;
    self.proxy=KCMessageProxy.new;self.proxy.target=self;
    [scripts addScriptMessageHandler:self.proxy name:@"kernalCharacter"];
    [scripts addUserScript:[[WKUserScript alloc] initWithSource:@"window.kernalNativeSceneKit=true;"
        injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];
    [scripts addUserScript:[[WKUserScript alloc] initWithSource:@"(() => {\n  const originalFetch=window.fetch.bind(window);\n  const sleep=ms=>new Promise(resolve=>setTimeout(resolve,ms));\n  window.fetch=async function(input,options={}) {\n    let url;\n    try {url=new URL(typeof input==='string'?input:input.url,location.href);} catch {return originalFetch(input,options);}\n    const method=String(options.method || (typeof input==='object'&&input.method) || 'GET').toUpperCase();\n    if(method!=='GET'||url.origin!==location.origin||!/^\\/v1\\/characters\\/[A-Za-z0-9_-]{32}$/.test(url.pathname)||url.search||url.hash||options.signal)\n      return originalFetch(input,options);\n    for(let attempt=0;;attempt++) {\n      const controller=new AbortController();const timer=setTimeout(()=>controller.abort(),20000);\n      try {\n        const response=await originalFetch(input,{...options,signal:controller.signal});\n        if(attempt===2||![408,429,500,502,503,504].includes(response.status))return response;\n        const retry=Number(response.headers.get('Retry-After'));\n        // Respect a long provider cooldown without turning it into a new job.\n        if(Number.isFinite(retry)&&retry>10)return response;\n        await response.body?.cancel();\n      } catch(error) {if(attempt===2)throw error;}\n      finally {clearTimeout(timer);}\n      await sleep(1000*(attempt+1));\n    }\n  };\n})();\n" injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];
    NSString *css=@"header,.hero,.search,.details,footer,.stage-controls{display:none!important}html,body,.shell,.workspace,.left,.stage{width:100%!important;height:100%!important;margin:0!important;padding:0!important;max-width:none!important;border:0!important;border-radius:0!important;overflow:hidden!important;background:transparent!important}.workspace{display:block!important}.empty{display:none!important}";
    NSString *javascript=[NSString stringWithFormat:@"const s=document.createElement('style');s.textContent=%@;document.head.appendChild(s);",[self jsonString:css]];
    [scripts addUserScript:[[WKUserScript alloc] initWithSource:javascript injectionTime:WKUserScriptInjectionTimeAtDocumentEnd forMainFrameOnly:YES]];
    config.userContentController=scripts;
    WKWebView *web=[[WKWebView alloc] initWithFrame:self.character.frame configuration:config];
    web.navigationDelegate=self; web.alpha=0; web.userInteractionEnabled=NO;
    web.opaque=NO; web.backgroundColor=UIColor.clearColor;
    web.scrollView.opaque=NO; web.scrollView.backgroundColor=UIColor.clearColor;
    web.scrollView.scrollEnabled=NO;
    [self.character.superview insertSubview:web belowSubview:self.character];
    self.web=web;
    __weak typeof(self) weakSelf=self;
    [config.websiteDataStore.httpCookieStore setCookie:cookie completionHandler:^{
        dispatch_async(dispatch_get_main_queue(), ^{
            KCCharacter *self=weakSelf;
            if (self && self.generation==generation && self.web==web) [web loadRequest:[NSURLRequest requestWithURL:KCOrigin()]];
        });
    }];
}
- (NSString *)jsonString:(NSString *)value {
    NSData *array=[NSJSONSerialization dataWithJSONObject:@[value] options:NSJSONWritingFragmentsAllowed error:nil];
    NSString *text=[[NSString alloc] initWithData:array encoding:NSUTF8StringEncoding];
    return [text substringWithRange:NSMakeRange(1,text.length-2)];
}
- (void)webView:(WKWebView *)web didFinishNavigation:(WKNavigation *)navigation {
    (void)navigation;
    if (web!=self.web || ![web.URL.host isEqualToString:KCOrigin().host] || !KCValidUID(self.uid)) return;
    NSString *javascript=[NSString stringWithFormat:@"(()=>{const run=()=>{const u=document.getElementById('uid'),r=document.getElementById('region'),f=document.getElementById('form');if(!u||!r||!f)return;u.value=%@;r.value='US';f.requestSubmit();};if(window.kernalStudioReady)run();else window.addEventListener('kernal-studio-ready',run,{once:true});})();",[self jsonString:self.uid]];
    [web evaluateJavaScript:javascript completionHandler:nil];
}
- (void)webView:(WKWebView *)web didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    (void)navigation;(void)error;
    if (web==self.web) {self.started=NO;self.retryAfter=CACurrentMediaTime()+20;
        [self setStatusText:@"No se pudo cargar el generador"];
        [self scheduleRetryForUID:self.uid generation:self.generation];}
}
- (void)webView:(WKWebView *)web decidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    NSURL *url=action.request.URL;
    BOOL valid=[url.scheme isEqualToString:@"https"] && [url.host isEqualToString:KCOrigin().host];
    decisionHandler(valid ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
}
- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
    (void)controller;
    // Keep the same WKScriptMessage origin check used by the last working
    // native-character build. The newer securityOrigin/main-frame gate was
    // silently dropping valid generator events on device.
    if (message.webView!=self.web || ![message.frameInfo.request.URL.host isEqualToString:KCOrigin().host] ||
        ![message.body isKindOfClass:NSDictionary.class]) return;
    NSDictionary *event=message.body;
    if (![event[@"uid"] isKindOfClass:NSString.class] ||
        ![event[@"uid"] isEqualToString:self.uid]) return;
    if ([event[@"kind"] isEqual:@"profile"]) {
        NSString *region=[event[@"region"] isKindOfClass:NSString.class] ? event[@"region"] : @"?";
        NSString *name=[event[@"name"] isKindOfClass:NSString.class] ? event[@"name"] : @"";
        NSDictionary *stats=[event[@"stats"] isKindOfClass:NSDictionary.class] ? event[@"stats"] : @{};
        NSDictionary *slots=[event[@"slots"] isKindOfClass:NSDictionary.class] ? event[@"slots"] : @{};
        self.pendingProfile=KCCProfile(@{@"uid":self.uid,@"name":name,@"region":region,@"stats":stats});
        self.pendingImages=NSMutableDictionary.new;self.cacheReady=NO;
        NSMutableDictionary *displayedImages=self.generatedNode&&[KDProfileUID isEqualToString:self.uid]?KDProfileImages.mutableCopy:nil;
        KDSetProfile(self.controller.view,self.uid,name,region,stats);
        NSMutableDictionary *images=slots.mutableCopy;
        NSDictionary *accountArt=[event[@"accountArt"] isKindOfClass:NSDictionary.class]?event[@"accountArt"]:@{};
        for(NSString *key in @[@"AVATAR",@"BANNER"]) if([accountArt[key] isKindOfClass:NSString.class]) images[key]=accountArt[key];
        if(displayedImages) {
            for(NSString *slot in displayedImages.allKeys)if(![images[slot] isKindOfClass:NSString.class])[displayedImages removeObjectForKey:slot];
            KDProfileImages=displayedImages;KDUpdate(self.controller.view);
        }
        [self loadClothing:images forUID:self.uid];
        [self setStatusText:nil];
        self.receivedProfile=YES;
        NSDictionary *incoming=self.pendingProfile;
        NSUInteger historyGeneration=self.generation;
        __weak typeof(self) historyWeak=self;
        KHUStoreProfile(self.controller.view,incoming,^(NSDictionary *merged){
            KCCharacter *strong=historyWeak;
            if(!strong||strong.generation!=historyGeneration||![strong.uid isEqual:merged[@"uid"]])return;
            strong.pendingProfile=merged;if(strong.cacheReady)strong.savedProfile=merged;
            NSMutableDictionary *kept=[KDProfileUID isEqual:strong.uid]?KDProfileImages.mutableCopy:nil;
            KDSetProfile(strong.controller.view,strong.uid,merged[@"name"],merged[@"region"],merged[@"stats"]);
            if(kept){KDProfileImages=kept;KDUpdate(strong.controller.view);}
            if(strong.cacheReady)[strong saveCachedPresentation];
        });
        NSUInteger generation=self.generation;
        __weak typeof(self) weakSelf=self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(45*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
            KCCharacter *self=weakSelf;
            if(self&&self.generation==generation&&[self.uid isEqualToString:event[@"uid"]]&&
               self.receivedProfile&&!self.receivedModel&&!self.generatedNode)
                [self setStatusText:@"El generador no entregó el modelo 3D; vuelve a consultar"];
        });
        return;
    }
    if ([event[@"kind"] isEqual:@"error"]) {
        self.started=NO;self.retryAfter=CACurrentMediaTime()+20;
        [self setStatusText:@"Perfil o modelo no disponible; personaje anterior conservado"];
        [self scheduleRetryForUID:self.uid generation:self.generation];
        return;
    }
    if (![event[@"kind"] isEqual:@"model"]) return;
    if (!KCModelEventHasManifest(event)) {
        self.started=NO;self.retryAfter=CACurrentMediaTime()+20;
        [self setStatusText:@"El generador envió un modelo incompleto o inválido"];
        return;
    }
    self.receivedModel=YES;
    // visualReady=false means the result may omit layers; let the strict native
    // GLB parser decide whether its meshes and textures are safe to install.
    [self acceptReadyForUID:event[@"uid"] pieces:[event[@"pieces"] integerValue]
        url:event[@"url"] sha256:event[@"sha256"]];
}
- (void)loadClothing:(NSDictionary *)slots forUID:(NSString *)uid {
    if (![slots isKindOfClass:NSDictionary.class] || !self.cookie || !self.session) return;
    NSUInteger generation=self.generation;
    for (NSString *slot in @[@"HEAD",@"TOP",@"PANTS",@"SHOES",@"AVATAR",@"BANNER"]) {
        NSString *path=slots[slot];
        if (![path isKindOfClass:NSString.class] || ![path hasPrefix:@"/v1/art/"] || path.length>128) continue;
        NSURL *url=[NSURL URLWithString:path relativeToURL:KCOrigin()];
        if (![url.host isEqualToString:KCOrigin().host] || ![url.scheme isEqualToString:@"https"]) continue;
        NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:12];
        [request setValue:[NSString stringWithFormat:@"%@=%@",self.cookie.name,self.cookie.value] forHTTPHeaderField:@"Cookie"];
        __weak typeof(self) weakSelf=self;
        NSURLSessionTask *task=[self.session dataTaskWithRequest:request completionHandler:^(NSData *data,NSURLResponse *response,NSError *error) {
            NSHTTPURLResponse *http=[response isKindOfClass:NSHTTPURLResponse.class]?(id)response:nil;
            NSString *mime=http.MIMEType.lowercaseString;
            if (error||http.statusCode!=200||data.length<32||data.length>1000000||
                !([mime isEqualToString:@"image/png"]||[mime isEqualToString:@"image/jpeg"]||[mime isEqualToString:@"image/webp"])) return;
            UIImage *image=[UIImage imageWithData:data];
            if (!image||image.size.width<1||image.size.height<1||image.size.width>2048||image.size.height>2048) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                KCCharacter *self=weakSelf;
                if (self&&generation==self.generation&&[self.uid isEqualToString:uid]&&
                    [[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"] isEqualToString:uid]) {
                    KDSetProfileImage(self.controller.view,uid,slot,image);
                    self.pendingImages[slot]=data;
                    if(self.cacheReady){self.savedImages[slot]=data;[self saveCachedPresentation];}
                }
            });
        }];
        [task resume];
    }
}
- (void)scheduleRetryForUID:(NSString *)uid generation:(NSUInteger)generation {
    if (!KCValidUID(uid)) return;
    __weak typeof(self) weakSelf=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(21*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        KCCharacter *self=weakSelf;
        if (self&&generation==self.generation&&![self.uid isEqualToString:@""]&&
            [[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"] isEqualToString:uid])
            [self startForUID:uid];
    });
}
- (BOOL)installNativeModel:(SCNNode *)model {
    if(!NSThread.isMainThread||!model.childNodes.count||!self.character.window)return NO;
    id rootValue=[self.character respondsToSelector:NSSelectorFromString(@"characterRootNode")]
        ? ((id(*)(id,SEL))objc_msgSend)(self.character,NSSelectorFromString(@"characterRootNode")) : nil;
    id viewValue=[self.character respondsToSelector:NSSelectorFromString(@"scnView")]
        ? ((id(*)(id,SEL))objc_msgSend)(self.character,NSSelectorFromString(@"scnView")) : nil;
    if(![rootValue isKindOfClass:SCNNode.class]||![viewValue isKindOfClass:SCNView.class])return NO;
    SCNNode *root=rootValue;
    SCNVector3 minimum,maximum;
    [model getBoundingBoxMin:&minimum max:&maximum];
    float height=maximum.y-minimum.y;
    if(!isfinite(height)||height<.1f||height>100.f)return NO;
    // Match the height and center of the original sakura_model.obj inside the
    // existing root. Character3DView's own horizontal pan keeps rotating root.
    float scale=2.43489f/height;
    model.scale=SCNVector3Make(scale,scale,scale);
    model.position=SCNVector3Make(-.00012f-(minimum.x+maximum.x)*.5f*scale,
                                  -.020196f-minimum.y*scale,
                                  -.06597f-(minimum.z+maximum.z)*.5f*scale);
    id head=[self.character respondsToSelector:NSSelectorFromString(@"headHighlightNode")]
        ? ((id(*)(id,SEL))objc_msgSend)(self.character,NSSelectorFromString(@"headHighlightNode")) : nil;
    id neck=[self.character respondsToSelector:NSSelectorFromString(@"neckHighlightNode")]
        ? ((id(*)(id,SEL))objc_msgSend)(self.character,NSSelectorFromString(@"neckHighlightNode")) : nil;
    id chest=[self.character respondsToSelector:NSSelectorFromString(@"chestHighlightNode")]
        ? ((id(*)(id,SEL))objc_msgSend)(self.character,NSSelectorFromString(@"chestHighlightNode")) : nil;
    NSMutableArray<SCNNode *> *old=NSMutableArray.new;
    for(SCNNode *node in root.childNodes)if(node!=head&&node!=neck&&node!=chest) [old addObject:node];
    if(!old.count)return NO;
    for(SCNNode *node in old)[node removeFromParentNode];
    [root addChildNode:model];
    if(!self.originalNodes)self.originalNodes=old.copy;
    self.generatedNode=model;self.character.hidden=NO;
    return YES;
}
- (void)acceptReadyForUID:(NSString *)uid pieces:(NSInteger)pieces url:(NSString *)path sha256:(NSString *)sha256 {
    if(![uid isEqualToString:self.uid]||
       ![[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"] isEqualToString:uid])return;
    if(KCValidUID([NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.PendingUID"])) {
        [self setStatusText:@"Esperando confirmación del Player ID"];return;
    }
    if(!self.session||!self.cookie) {[self setStatusText:@"La sesión del generador no está disponible"];return;}
    if(self.modelTask)return;
    if(pieces<1||![path isKindOfClass:NSString.class]||path.length>160||
       ![sha256 isKindOfClass:NSString.class]||sha256.length!=64) {
        self.started=NO;self.retryAfter=CACurrentMediaTime()+20;
        [self setStatusText:@"El modelo recibido no pasó la validación"];return;
    }
    NSRegularExpression *modelPath=[NSRegularExpression regularExpressionWithPattern:@"^/v1/characters/[A-Za-z0-9_-]{32}/model\\.glb$" options:0 error:nil];
    NSRegularExpression *digest=[NSRegularExpression regularExpressionWithPattern:@"^[0-9a-f]{64}$" options:0 error:nil];
    if([modelPath numberOfMatchesInString:path options:0 range:NSMakeRange(0,path.length)]!=1||
       [digest numberOfMatchesInString:sha256 options:0 range:NSMakeRange(0,sha256.length)]!=1) {
        self.started=NO;self.retryAfter=CACurrentMediaTime()+20;
        [self setStatusText:@"La dirección o integridad del modelo no es válida"];return;
    }
    NSURL *url=[NSURL URLWithString:path relativeToURL:KCOrigin()];
    if(![url.scheme isEqualToString:@"https"]||![url.host isEqualToString:KCOrigin().host]||url.query) {
        self.started=NO;self.retryAfter=CACurrentMediaTime()+20;
        [self setStatusText:@"No se pudo validar el origen del modelo"];return;
    }
    NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    [request setValue:[NSString stringWithFormat:@"%@=%@",self.cookie.name,self.cookie.value] forHTTPHeaderField:@"Cookie"];
    [self setStatusText:@"Preparando personaje 3D"];
    NSUInteger generation=self.generation;
    __weak typeof(self) weakSelf=self;
    self.modelTask=[self.session dataTaskWithRequest:request completionHandler:^(NSData *data,NSURLResponse *response,NSError *error) {
        NSHTTPURLResponse *http=[response isKindOfClass:NSHTTPURLResponse.class]?(id)response:nil;
        SCNNode *model=nil;
        NSString *failure=nil;
        if(error) failure=@"No se pudo descargar el modelo";
        else if(http.statusCode!=200) failure=[NSString stringWithFormat:@"El servidor devolvió HTTP %ld al descargar el modelo",(long)http.statusCode];
        else if(data.length<28||data.length>12000000) failure=@"El tamaño del modelo no es compatible";
        if(!error&&http.statusCode==200&&data.length>=28&&data.length<=12000000) {
            unsigned char bytes[CC_SHA256_DIGEST_LENGTH];
            CC_SHA256(data.bytes,(CC_LONG)data.length,bytes);
            NSMutableString *actual=NSMutableString.new;
            for(int i=0;i<CC_SHA256_DIGEST_LENGTH;i++)[actual appendFormat:@"%02x",bytes[i]];
            if(![actual isEqualToString:sha256]) failure=@"La verificación SHA-256 del modelo falló";
            else {model=KCNodeFromGLB(data);if(!model)failure=@"KERNAL no pudo leer la estructura 3D de este modelo";}
        }
        dispatch_async(dispatch_get_main_queue(),^{
            KCCharacter *self=weakSelf;
            if(!self||generation!=self.generation||![self.uid isEqualToString:uid])return;
            self.modelTask=nil;
            if(model&&self.controller.viewIfLoaded.window&&
               !KCValidUID([NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.PendingUID"])&&
               [[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"] isEqualToString:uid]&&
               [self installNativeModel:model]) {
                self.validatedModelData=data;self.validatedModelHash=sha256;
                self.savedProfile=self.pendingProfile;self.savedImages=self.pendingImages.mutableCopy?:NSMutableDictionary.new;
                self.cacheReady=YES;[self saveCachedPresentation];
                [self setStatusText:nil];
            } else {
                self.started=NO;self.retryAfter=CACurrentMediaTime()+20;
                [self setStatusText:[NSString stringWithFormat:@"%@; personaje anterior conservado",failure?:@"No se pudo instalar el modelo"]];
            }
        });
    }];
    [self.modelTask resume];
}
- (void)saveCachedPresentation {
    if(!self.cacheReady||![self.uid isEqualToString:[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"]]||
       KCValidUID([NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.PendingUID"]))return;
    NSDictionary *snapshot=KCCSnapshot(self.uid,self.cacheOwner,self.cacheLicense,self.savedProfile,self.validatedModelData,self.validatedModelHash,self.savedImages);
    if(!snapshot)return;
    UIBackgroundTaskIdentifier task=[UIApplication.sharedApplication beginBackgroundTaskWithExpirationHandler:nil];
    NSUInteger epoch=KHEpoch;__weak typeof(self) weak=self;
    dispatch_async(KCCQueue(),^{
        BOOL saved=KCCWrite(snapshot);
        dispatch_async(dispatch_get_main_queue(),^{
            KCCharacter *strong=weak;
            if(!saved&&epoch==KHEpoch&&[strong.uid isEqual:snapshot[@"uid"]]&&[snapshot[@"uid"]isEqual:[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"]]){KHUStorageFailed=YES;KDUpdate(strong.controller.view);}
            if(task!=UIBackgroundTaskInvalid)[UIApplication.sharedApplication endBackgroundTask:task];
        });
    });
}
- (void)restoreCachedForUID:(NSString *)uid generation:(NSUInteger)generation {
    if(!self.cacheOwner.length||!self.cacheLicense.length)return;
    self.character.hidden=YES;
    NSString *owner=self.cacheOwner,*license=self.cacheLicense,*region=KHReg(KHRegion)?KHRegion.copy:@"US";
    __weak typeof(self) weakSelf=self;
    dispatch_async(KCCQueue(),^{
        NSDictionary *snapshot=KCCReadRegion(uid,owner,license,region);
        NSDictionary *history=KHUDiskProfile(uid,owner,license,region);
        SCNNode *model=snapshot?KCNodeFromGLB(snapshot[@"model"]):nil;
        NSMutableDictionary *images=NSMutableDictionary.new;
        for(NSString *slot in snapshot[@"images"]) {
            UIImage *image=[UIImage imageWithData:snapshot[@"images"][slot]];
            if(image.size.width>0&&image.size.height>0&&image.size.width<=2048&&image.size.height<=2048)images[slot]=image;
        }
        dispatch_async(dispatch_get_main_queue(),^{
            KCCharacter *self=weakSelf;
            if(!self||self.generation!=generation||![self.uid isEqualToString:uid]||
               ![[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"] isEqualToString:uid]||
               KCValidUID([NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.PendingUID"]))return;
            self.character.hidden=NO;
            if(self.generatedNode)return; // a fresh network result already won
            if(!model||![self installNativeModel:model])return;
            self.validatedModelData=snapshot[@"model"];self.validatedModelHash=snapshot[@"sha256"];
            self.savedProfile=snapshot[@"profile"];self.savedImages=[snapshot[@"images"] mutableCopy];
            if(!self.cacheLicense.length)self.cacheLicense=snapshot[@"license"];
            if(!self.receivedProfile) {
                NSDictionary *profile=history[@"profile"]?:snapshot[@"profile"];
                KHUAccept(history,self.controller.view);
                NSMutableDictionary *cachedStats=[profile[@"stats"]mutableCopy];if(cachedStats[@"accountStatus"])cachedStats[@"accountStatusCached"]=@YES;
                KDSetProfile(self.controller.view,uid,profile[@"name"],profile[@"region"],cachedStats);
                for(NSString *slot in images)KDSetProfileImage(self.controller.view,uid,slot,images[slot]);
            }
            [self setStatusText:nil];
        });
    });
}
@end

static void KCInstall(UIViewController *controller) {
    if (!controller.viewIfLoaded.window) return;
    id character=[controller respondsToSelector:NSSelectorFromString(@"character3DView")]
        ? ((id(*)(id,SEL))objc_msgSend)(controller,NSSelectorFromString(@"character3DView")) : nil;
    if (![character isKindOfClass:UIView.class] || ((UIView *)character).bounds.size.width<50 ||
        ((UIView *)character).bounds.size.height<50) return;
    KCCharacter *bridge=objc_getAssociatedObject(controller.view,KCCoordinatorKey);
    if (!bridge) {
        bridge=KCCharacter.new;bridge.controller=controller;bridge.character=character;
        objc_setAssociatedObject(controller.view,KCCoordinatorKey,bridge,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [bridge syncLayout];
    if (KCValidUID([NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.PendingUID"])) {
        [bridge setStatusText:@"Esperando confirmación del Player ID"];
        return;
    }
    NSString *uid=[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"];
    if (KCValidUID(uid)) [bridge startForUID:uid];
    else [bridge setStatusText:@"Introduce tu Player ID"];
}

static void KCAction(id navigation,SEL selector,id sender) {
    UIView *host=[navigation superview]; NSInteger tag=[sender respondsToSelector:@selector(tag)] ? [sender tag] : 0;
    if(tag==0x4653A130) {
        KRForget();
        KCCharacter *bridge=objc_getAssociatedObject(host,KCCoordinatorKey);
        [bridge stop];bridge.uid=nil;KCEnteredLicense=nil;KCCClear();KHUSnapshot=nil;KHURequest=nil;KHULoadGeneration++;
        KDProfileUID=nil;KDProfileName=nil;KDProfileRegion=nil;KDProfileStats=nil;KDProfileImages=nil;KDUpdate(host);
    }
    if (KCOriginalAction) ((void(*)(id,SEL,id))KCOriginalAction)(navigation,selector,sender);
    if (tag==0x4653A130) {
        KCCharacter *bridge=objc_getAssociatedObject(host,KCCoordinatorKey);
        [bridge stop]; KCEnteredLicense=nil;
    } else if (tag==0x46535051) {
        KCCharacter *bridge=objc_getAssociatedObject(host,KCCoordinatorKey);
        bridge.started=NO;bridge.retryAfter=0;
        NSString *uid=[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"];
        if (KCValidUID(uid)) [bridge startForUID:uid];
    }
}

static void KCInstallActionHook(Class navClass) {
    if (!navClass || objc_getAssociatedObject(navClass,KCHookedNavKey)) return;
    SEL selector=NSSelectorFromString(@"ffStage5Action:");
    Method method=class_getInstanceMethod(navClass,selector);
    if (!method || method_getNumberOfArguments(method)!=3 || *method_getTypeEncoding(method)!='v') return;
    KCOriginalAction=method_getImplementation(method);
    if (!class_addMethod(navClass,selector,(IMP)KCAction,method_getTypeEncoding(method)))
        KCOriginalAction=method_setImplementation(class_getInstanceMethod(navClass,selector),(IMP)KCAction);
    objc_setAssociatedObject(navClass,KCHookedNavKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void KCInstallLoginHook(void) {
    Class cls=NSClassFromString(@"LoginViewController"); SEL selector=NSSelectorFromString(@"handleLogin");
    Method method=cls ? class_getInstanceMethod(cls,selector) : NULL;
    if (!method || method_getNumberOfArguments(method)!=2 || *method_getTypeEncoding(method)!='v') return;
    KCOriginalLogin=method_getImplementation(method);
    if (!class_addMethod(cls,selector,(IMP)KCHandleLogin,method_getTypeEncoding(method)))
        KCOriginalLogin=method_setImplementation(class_getInstanceMethod(cls,selector),(IMP)KCHandleLogin);
}
