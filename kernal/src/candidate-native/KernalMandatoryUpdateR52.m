#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <stdatomic.h>
#import <stdbool.h>
#import "UpdatePolicy.m"
#import "UpdatePoster.m"
#import "BundleIntegrity.m"
#import "SecurityReporter.m"
#ifdef KI_INTEGRITY_FIXTURE
static BOOL KIFixtureValid=YES;
static NSTimeInterval KIFixtureVerificationDelay=0;
#endif

static atomic_bool KUAccessBlocked=true;
__attribute__((visibility("default"))) BOOL KernalAppUpdateAccessBlocked(void){return atomic_load_explicit(&KUAccessBlocked,memory_order_acquire);}
// Pending checks remain fail-closed without presenting an update/error card.
// This clear input shield never replaces a root, window or first responder.
@interface KUSilentVerificationShield:UIView @end
@implementation KUSilentVerificationShield
-(instancetype)initWithFrame:(CGRect)frame{
    if((self=[super initWithFrame:frame])){self.backgroundColor=UIColor.clearColor;self.opaque=NO;self.userInteractionEnabled=YES;self.accessibilityViewIsModal=YES;self.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;}
    return self;
}
-(BOOL)accessibilityPerformEscape{return NO;}
@end
@interface KUMandatoryUpdate:NSObject<NSURLSessionTaskDelegate>
@property(nonatomic,strong)KUPolicyStore *store;
@property(nonatomic,strong)NSURLSession *session;
@property(nonatomic,strong)NSURLSessionDataTask *task;
@property(nonatomic,strong)NSTimer *timer;
@property(nonatomic,strong)NSMapTable<UIWindow *,KUUpdatePoster *> *posters;
@property(nonatomic,strong)NSMapTable<UIWindow *,KUSilentVerificationShield *> *pendingShields;
@property(nonatomic)BOOL renderScheduled;
@property(nonatomic,strong)NSTimer *visibilityTimer;
@property(nonatomic,copy)NSString *status;
@property(nonatomic,copy)NSString *ticketNonce;
@property(nonatomic,copy)NSString *ticketRelease;
@property(nonatomic)BOOL busy;
@property(nonatomic)BOOL checking;
@property(nonatomic)BOOL manual;
@property(nonatomic,strong)KSSecurityReporter *securityReporter;
@property(nonatomic)BOOL integrityChecked;
@property(nonatomic)BOOL integrityValid;
@property(nonatomic)BOOL integrityChecking;
-(void)verifyIntegrity;
+(instancetype)shared;
-(void)start;
-(void)check;
-(void)render;
-(void)update;
@end
@implementation KUMandatoryUpdate
+(instancetype)shared{static KUMandatoryUpdate *value;static dispatch_once_t once;dispatch_once(&once,^{value=self.new;});return value;}
-(void)start{
    if(self.store)return;
    NSURL *file=[NSBundle.mainBundle URLForResource:@"KernalUpdate"withExtension:@"plist"];
    NSData *data=file?[NSData dataWithContentsOfURL:file]:nil;
    NSDictionary *raw=data.length>0&&data.length<4096?[NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:nil error:nil]:nil;
    NSDictionary *config=KUValidateConfig(raw,NSBundle.mainBundle.bundleIdentifier);
    NSString *support=NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,NSUserDomainMask,YES).firstObject;
    KDGConfigure(config);KRAConfigure(config);
    self.store=[[KUPolicyStore alloc]initWithConfig:config path:[support stringByAppendingPathComponent:@"KERNAL/UpdatePolicy-v1.dat"]];
    self.posters=[NSMapTable strongToStrongObjectsMapTable];
    self.pendingShields=[NSMapTable strongToStrongObjectsMapTable];
    self.securityReporter=[[KSSecurityReporter alloc]initWithPath:[support stringByAppendingPathComponent:@"KERNAL/SecurityReport-v1.dat"]];
    NSURLSessionConfiguration *cfg=NSURLSessionConfiguration.ephemeralSessionConfiguration;cfg.URLCache=nil;cfg.URLCredentialStorage=nil;cfg.HTTPShouldSetCookies=NO;cfg.HTTPCookieStorage=nil;cfg.timeoutIntervalForRequest=15;cfg.timeoutIntervalForResource=20;cfg.requestCachePolicy=NSURLRequestReloadIgnoringLocalCacheData;
    self.session=[NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:nil];
    __weak typeof(self) weak=self;
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note){[weak render];[weak verifyIntegrity];[weak check];}];
    [NSNotificationCenter.defaultCenter addObserverForName:UISceneDidActivateNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note){[weak render];}];
    [NSNotificationCenter.defaultCenter addObserverForName:UISceneDidDisconnectNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note){for(UIWindow *window in weak.posters.keyEnumerator.allObjects)if(window.windowScene==note.object){KUUpdatePoster *poster=[weak.posters objectForKey:window];[poster removeFromSuperview];[weak.posters removeObjectForKey:window];}
        for(UIWindow *window in weak.pendingShields.keyEnumerator.allObjects)if(window.windowScene==note.object){[[weak.pendingShields objectForKey:window]removeFromSuperview];[weak.pendingShields removeObjectForKey:window];}}];
    self.timer=[NSTimer scheduledTimerWithTimeInterval:60 repeats:YES block:^(NSTimer *timer){if(UIApplication.sharedApplication.applicationState==UIApplicationStateActive){[weak render];[weak verifyIntegrity];[weak check];}}];
    [self render];[self verifyIntegrity];
}
-(void)verifyIntegrity{
    if(self.integrityChecking)return;self.integrityChecking=YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
#ifdef KI_INTEGRITY_FIXTURE
        [NSThread sleepForTimeInterval:KIFixtureVerificationDelay];
        BOOL valid=KIFixtureValid;BOOL verified=valid;BOOL reportable=!valid;
#else
        BOOL reportable=NO;BOOL verified=KIProductionVerifyReportable(&reportable);
        BOOL valid=KERNAL_INTEGRITY_ENFORCED?verified:YES;
#endif
        dispatch_async(dispatch_get_main_queue(),^{self.integrityChecked=YES;self.integrityValid=valid;self.integrityChecking=NO;
            KDGEvent(@"integrity.result",(verified||!KERNAL_INTEGRITY_ENFORCED)?@"info":@"warning",@{@"outcome":verified?@"ok":@"mismatch"});
            if(!valid){[self.task cancel];self.checking=NO;self.busy=NO;self.status=@"Esta instalación no coincide con la versión del dueño. Solicita un enlace de instalación válido.";}
            if(!verified&&KERNAL_INTEGRITY_ENFORCED&&reportable)[self.securityReporter report:self.store.config bundle:NSBundle.mainBundle.bundleIdentifier];
            if(verified)[self.securityReporter resolved];
            if(valid){KGRAcceptTrustedPolicy(self.store.policy);[self check];}[self render];
        });
    });
}
-(void)post:(NSString *)path body:(NSDictionary *)body completion:(void(^)(NSData *,NSInteger))completion{
    if(!self.integrityValid||!self.store.config){completion(nil,0);return;}
    NSURL *url=[NSURL URLWithString:path relativeToURL:[NSURL URLWithString:self.store.config[@"origin"]]];
    NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:url];request.HTTPMethod=@"POST";request.HTTPBody=[NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    [request setValue:@"application/json"forHTTPHeaderField:@"Content-Type"];
    [request setValue:[@"Bearer "stringByAppendingString:self.store.config[@"credential"]]forHTTPHeaderField:@"Authorization"];
    self.task=[self.session dataTaskWithRequest:request completionHandler:^(NSData *data,NSURLResponse *response,NSError *error){
        NSInteger code=[response isKindOfClass:NSHTTPURLResponse.class]?[(NSHTTPURLResponse *)response statusCode]:0;
        if(error||data.length>16384)data=nil;
        dispatch_async(dispatch_get_main_queue(),^{completion(data,code);});
    }];[self.task resume];
}
-(NSDictionary *)body:(NSString *)nonce{
    return @{@"client":self.store.config[@"client"]?:@0,@"current_revision":self.store.config[@"revision"]?:@0,@"nonce":nonce};
}
-(void)check{
    if(!self.integrityValid){[self render];return;}
    if(self.checking||self.busy)return;
    if(!self.store.config){self.status=@"No se pudo comprobar la versión de esta instalación.";[self render];return;}
    self.checking=YES;[self render];NSString *nonce=NSUUID.UUID.UUIDString;
    [self post:@"/v1/policy"body:[self body:nonce]completion:^(NSData *data,NSInteger code){
        self.checking=NO;
        BOOL accepted=code==200&&[self.store accept:data nonce:nonce];if(accepted){KGRAcceptTrustedPolicy(self.store.policy);KRAAcceptTrustedPolicy(self.store.policy);}
        KDGEvent(accepted?@"policy.accept":@"policy.reject",accepted?@"info":@"warning",@{@"status":@(code),@"area":@"update"});
        self.status=accepted?@"":@"No se pudo comprobar la actualización. Revisa tu conexión y toca Actualizar.";
        [self render];
        if(self.manual&&accepted&&![self.store blocked]){
            self.manual=NO;
            UIWindow *window=[self normalWindow];UIViewController *host=window.rootViewController;
            while(host.presentedViewController)host=host.presentedViewController;
            if(host.viewIfLoaded.window){UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"KERNAL actualizado"message:[NSString stringWithFormat:@"Tienes la versión R%@.",self.store.config[@"revision"]]preferredStyle:UIAlertControllerStyleAlert];[alert addAction:[UIAlertAction actionWithTitle:@"Cerrar"style:UIAlertActionStyleCancel handler:nil]];[host presentViewController:alert animated:YES completion:nil];}
        }
    }];
}
-(NSArray<UIWindow *> *)applicationWindows{
    NSMutableOrderedSet *windows=NSMutableOrderedSet.new;
    for(UIScene *scene in UIApplication.sharedApplication.connectedScenes){
        if(![scene isKindOfClass:UIWindowScene.class]||(scene.activationState!=UISceneActivationStateForegroundActive&&scene.activationState!=UISceneActivationStateForegroundInactive))continue;
        for(UIWindow *window in ((UIWindowScene *)scene).windows)if([self isApplicationWindow:window])[windows addObject:window];
    }
    if(!windows.count)for(UIWindow *window in UIApplication.sharedApplication.windows)if([self isApplicationWindow:window])[windows addObject:window];
    return windows.array;
}
-(BOOL)isApplicationWindow:(UIWindow *)window{
    if(window.hidden||window.alpha<=.01||!window.rootViewController||CGRectIsEmpty(window.bounds))return NO;
    NSString *name=NSStringFromClass(window.class);
    if([name containsString:@"Keyboard"]||[name containsString:@"TextEffects"]||[name containsString:@"InputSet"])return NO;
    return YES;
}
-(UIWindow *)normalWindow{NSArray *windows=[self applicationWindows];for(UIWindow *w in windows)if(w.isKeyWindow)return w;return windows.firstObject;}
-(void)retryRender{
    if(self.renderScheduled)return;self.renderScheduled=YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.1*NSEC_PER_SEC)),dispatch_get_main_queue(),^{self.renderScheduled=NO;if(UIApplication.sharedApplication.applicationState==UIApplicationStateActive)[self render];});
}
-(void)render{
    if(!NSThread.isMainThread)return;
    BOOL blocked=!self.integrityValid||!self.store||[self.store blocked];atomic_store_explicit(&KUAccessBlocked,blocked,memory_order_release);
    if(!blocked){
        for(KUSilentVerificationShield *shield in self.pendingShields.objectEnumerator)[shield removeFromSuperview];
        [self.pendingShields removeAllObjects];
        [self.visibilityTimer invalidate];self.visibilityTimer=nil;
        for(KUUpdatePoster *poster in self.posters.objectEnumerator){poster.backgroundImageView.image=nil;[poster removeFromSuperview];}
        [self.posters removeAllObjects];return;
    }
    // Only a view attached to existing application windows: no controller
    // presentation, replacement root, extra window or key-window handoff.
    if(!self.visibilityTimer){__weak typeof(self) weak=self;self.visibilityTimer=[NSTimer timerWithTimeInterval:.25 repeats:YES block:^(NSTimer *timer){if(UIApplication.sharedApplication.applicationState==UIApplicationStateActive)[weak render];}];[NSRunLoop.mainRunLoop addTimer:self.visibilityTimer forMode:NSRunLoopCommonModes];}
    if(UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;
    BOOL mandatory=[self.store.policy[@"mandatory"]boolValue];
    BOOL pending=!self.integrityChecked||(self.integrityValid&&self.store.config&&!mandatory&&self.checking);
    if(pending){
        for(KUUpdatePoster *poster in self.posters.objectEnumerator){poster.backgroundImageView.image=nil;[poster removeFromSuperview];}
        [self.posters removeAllObjects];
        NSArray *windows=[self applicationWindows];
        for(UIWindow *window in self.pendingShields.keyEnumerator.allObjects)if(![windows containsObject:window]){[[self.pendingShields objectForKey:window]removeFromSuperview];[self.pendingShields removeObjectForKey:window];}
        for(UIWindow *window in windows){
            KUSilentVerificationShield *shield=[self.pendingShields objectForKey:window];
            if(!shield){shield=[[KUSilentVerificationShield alloc]initWithFrame:window.bounds];[self.pendingShields setObject:shield forKey:window];}
            shield.frame=window.bounds;shield.layer.zPosition=10000;
            if(shield.superview!=window)[window addSubview:shield];
            if(window.subviews.lastObject!=shield)[window bringSubviewToFront:shield];
        }
        return;
    }
    for(KUSilentVerificationShield *shield in self.pendingShields.objectEnumerator)[shield removeFromSuperview];
    [self.pendingShields removeAllObjects];
    NSString *title=mandatory?@"Nueva\nActualización":(self.checking?@"Comprobando\nversión":@"Conexión\nnecesaria");
    NSString *message=mandatory?@"Una nueva versión de KERNAL iOS está disponible. Actualiza para seguir usando la app.":@"Conéctate a Internet para comprobar que tienes la versión actual de KERNAL iOS.";
    if(!self.integrityValid&&KERNAL_INTEGRITY_ENFORCED){title=@"Instalación\nno válida";message=@"Se detectaron archivos ausentes o modificados. Solicita la versión original al dueño.";}
    NSString *detail=self.status;
    if(!detail.length&&mandatory)detail=[NSString stringWithFormat:@"Versión R%@ disponible. La función se apagará de forma segura antes de actualizar.",self.store.policy[@"latest_revision"]];
    NSArray *windows=[self applicationWindows];
    for(UIWindow *window in self.posters.keyEnumerator.allObjects)if(![windows containsObject:window]){[[self.posters objectForKey:window]removeFromSuperview];[self.posters removeObjectForKey:window];}
    for(UIWindow *window in windows){
        KUUpdatePoster *poster=[self.posters objectForKey:window];
        if(!poster){
            poster=[[KUUpdatePoster alloc]initWithFrame:window.bounds];poster.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
            __weak typeof(self) weak=self;poster.onUpdate=^{[weak update];};[self.posters setObject:poster forKey:window];
        }
        BOOL attach=poster.superview!=window;
        if(attach){[window endEditing:YES];[window addSubview:poster];}
        poster.frame=window.bounds;poster.hidden=NO;poster.alpha=1;poster.userInteractionEnabled=YES;
        poster.layer.zPosition=10000;
        [poster showTitle:title message:message status:detail busy:self.busy||self.checking||self.integrityChecking];
        if(window.subviews.lastObject!=poster)[window bringSubviewToFront:poster];
        [poster setNeedsLayout];[poster layoutIfNeeded];
        if(attach)UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification,poster.update);
    }
}
-(void)update{
    if(!self.integrityValid){[self verifyIntegrity];return;}
    if(self.busy||self.checking)return;
    if(![self.store.policy[@"mandatory"]boolValue]){[self check];return;}
    self.busy=YES;self.status=@"Preparando la actualización…";[self render];
    void(*prepare)(void(^)(BOOL,NSString *))=(void *)dlsym(RTLD_DEFAULT,"KernalPrepareForAppUpdate");
    if(!prepare){self.busy=NO;self.status=@"No se pudo preparar esta instalación para actualizar.";[self render];return;}
    prepare(^(BOOL ready,NSString *message){dispatch_async(dispatch_get_main_queue(),^{
        if(!ready){self.busy=NO;self.status=@"Espera a que termine la operación. Después toca Actualizar para reintentar.";[self render];return;}
        if(![self.ticketRelease isEqual:self.store.policy[@"release_id"]])self.ticketNonce=nil;
        if(!self.ticketNonce)self.ticketNonce=NSUUID.UUID.UUIDString;self.ticketRelease=self.store.policy[@"release_id"];
        NSMutableDictionary *body=[[self body:self.ticketNonce]mutableCopy];body[@"expected_release"]=self.ticketRelease;
        [self post:@"/v1/ticket"body:body completion:^(NSData *data,NSInteger code){
            NSDictionary *ticket=code==200?KUDecodeEnvelope(data,self.store.config,@"ticket",self.ticketNonce):nil;
            NSURL *manifest=ticket&&[ticket[@"release_id"]isEqual:self.ticketRelease]&&[ticket[@"latest_revision"]isEqual:self.store.policy[@"latest_revision"]]?KUManifestURL(ticket,self.store.config):nil;
            if(!manifest){self.busy=NO;self.status=@"No se pudo abrir el instalador. Revisa la conexión y toca Actualizar para reintentar.";
                if(code==409){self.ticketNonce=nil;self.status=@"La versión disponible cambió. Toca Actualizar después de comprobarla.";[self check];}
                [self render];return;}
            NSURL *url=KUInstallerURL(manifest);self.status=@"Confirma la instalación de la nueva versión en iOS.";[self render];
            [UIApplication.sharedApplication openURL:url options:@{} completionHandler:^(BOOL opened){dispatch_async(dispatch_get_main_queue(),^{self.busy=NO;self.status=opened?@"Completa la instalación para continuar. Si la cancelaste, toca Actualizar otra vez.":@"No se pudo abrir el instalador de iOS. Toca Actualizar para reintentar.";[self render];});}];
        }];
    });});
}
-(void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didFinishCollectingMetrics:(NSURLSessionTaskMetrics *)metrics{KDGRecordMetrics(task,metrics,@"update");}
-(void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void(^)(NSURLRequest *))completion{completion(nil);}
@end
static UIAction *KUUpdateAction(UIViewController *controller){return [UIAction actionWithTitle:@"Actualizar app"image:[UIImage systemImageNamed:@"arrow.down.circle"]identifier:@"kernal.update-app"handler:^(__kindof UIAction *action){KUMandatoryUpdate *manager=KUMandatoryUpdate.shared;manager.manual=YES;[manager check];}];}
#ifndef KU_MANDATORY_FIXTURE
static void KUStartWhenReady(void){
    dispatch_async(dispatch_get_main_queue(),^{
        UIApplication *app=UIApplication.sharedApplication;
        KUMandatoryUpdate *manager=KUMandatoryUpdate.shared;
        // Keep the application's original root/key window throughout startup.
        // No network, overlay or resource parsing before its first active window.
        if(app.applicationState==UIApplicationStateActive&&[manager normalWindow].rootViewController)[manager start];
    });
}
__attribute__((constructor))static void KUAutoStart(void){
    dispatch_async(dispatch_get_main_queue(),^{
        NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
        for(NSString *name in @[UIApplicationDidFinishLaunchingNotification,UIApplicationDidBecomeActiveNotification,UISceneDidActivateNotification])
            [center addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note){KUStartWhenReady();}];
        KUStartWhenReady();
    });
}
#endif
