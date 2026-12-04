// Native JSON polling; same authenticated endpoints and same provider budget.
// No web page, JavaScript engine or WebGL assets are needed by the native viewer.
@interface KNTTransport:NSObject
@property(nonatomic,strong)NSURLSession *session;
@property(nonatomic,strong)NSHTTPCookie *cookie;
@property(nonatomic,strong)NSURL *origin;
@property(nonatomic,copy)NSString *uid,*requestID,*lastModel;
@property(nonatomic,copy)NSDictionary *lastProfile;
@property(nonatomic,strong)NSNumber *lastPartial;
@property(nonatomic,copy)NSString *diagnosticLastState;
@property(nonatomic,copy)void(^event)(NSDictionary *);
@property(nonatomic,copy)void(^failure)(BOOL);
@property(nonatomic,copy)BOOL(^foreground)(void);
@property(nonatomic,strong)NSURLSessionTask *task;
@property(nonatomic)BOOL cancelled,busy,hasModel;
@property(nonatomic)NSUInteger transientAttempts;
@property(nonatomic)CFTimeInterval deadline,paused;
-(void)start;
-(void)cancel;
-(void)poll;
@end
@implementation KNTTransport
-(BOOL)current{ return !self.cancelled&&self.event!=nil; }
-(void)cancel{self.cancelled=YES;self.event=nil;self.failure=nil;[self.task cancel];self.task=nil;}
-(void)fail:(BOOL)permanent{
 KDGEvent(@"transport.state",@"error",@{@"state":@"failed",@"available":@(permanent?0:1),@"cause_code":@"RESPONSE_INVALID"});
    if(![self current])return;void(^callback)(BOOL)=self.failure;[self cancel];if(callback)callback(permanent);
}
-(void)later:(NSTimeInterval)delay{
    __weak typeof(self) weak=self;dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(delay*NSEC_PER_SEC)),dispatch_get_main_queue(),^{[weak poll];});
}
-(void)request:(NSString *)path body:(NSDictionary *)body completion:(void(^)(NSDictionary *,NSInteger,NSInteger))completion{
    if(![self current])return;
    NSURL *url=[NSURL URLWithString:path relativeToURL:self.origin];
    if(![url.scheme isEqual:@"https"]||![url.host isEqual:self.origin.host]||url.query||url.user||url.password){[self fail:YES];return;}
    NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    request.HTTPMethod=body?@"POST":@"GET";[request setValue:@"application/json"forHTTPHeaderField:@"Accept"];
    [request setValue:[NSString stringWithFormat:@"%@=%@",self.cookie.name,self.cookie.value]forHTTPHeaderField:@"Cookie"];
    if(body){request.HTTPBody=[NSJSONSerialization dataWithJSONObject:body options:0 error:nil];[request setValue:@"application/json"forHTTPHeaderField:@"Content-Type"];}
    self.busy=YES;NSTimeInterval diagnosticStart=NSProcessInfo.processInfo.systemUptime;KDGEvent(@"network.request",@"info",@{@"area":@"basic",@"phase":body?@"start":@"request"});__weak typeof(self) weak=self;
    self.task=[self.session dataTaskWithRequest:request completionHandler:^(NSData *bytes,NSURLResponse *response,NSError *error){
        NSHTTPURLResponse *http=[response isKindOfClass:NSHTTPURLResponse.class]?(id)response:nil;
        BOOL source=[http.URL.host isEqual:url.host]&&[http.URL.scheme isEqual:@"https"]&&[http.URL.path isEqual:url.path]&&!http.URL.query;
        NSDictionary *json=!error&&source&&bytes.length>0&&bytes.length<=262144&&[http.MIMEType.lowercaseString isEqual:@"application/json"]?[NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil]:nil;
        if(![json isKindOfClass:NSDictionary.class])json=nil;
        NSInteger retry=MIN(60,MAX(0,[http.allHeaderFields[@"Retry-After"]integerValue]));
        KDGNetworkResultNamed(@"basic",body?@"character.submit":@"character.poll",error,http.statusCode,bytes.length,NSProcessInfo.processInfo.systemUptime-diagnosticStart,!source?@"UNTRUSTED_REDIRECT":!json?@"RESPONSE_INVALID":nil);
        dispatch_async(dispatch_get_main_queue(),^{KNTTransport *strong=weak;if(![strong current])return;strong.busy=NO;strong.task=nil;completion(json,error?0:(source?http.statusCode:0),retry);});
    }];[self.task resume];
}
-(void)start{
    if(self.cancelled||self.busy||self.requestID.length||!self.session||!self.cookie||!self.origin||!self.uid.length)return;
    BOOL active=self.foreground?self.foreground():UIApplication.sharedApplication.applicationState==UIApplicationStateActive;
    if(!active){__weak typeof(self) weak=self;dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_main_queue(),^{[weak start];});return;}
    self.deadline=CACurrentMediaTime()+240;__weak typeof(self) weak=self;
    [self request:@"/v1/characters"body:@{@"uid":self.uid,@"region":@"US"}completion:^(NSDictionary *json,NSInteger code,NSInteger retry){
        KNTTransport *strong=weak;if(![strong current])return;
        NSString *ident=json[@"requestId"];
        if(code!=202||![ident isKindOfClass:NSString.class]||[ident rangeOfString:@"^[A-Za-z0-9_-]{32}$"options:NSRegularExpressionSearch].location==NSNotFound){[strong fail:NO];return;}
        strong.requestID=ident;[strong poll];
    }];
}
-(void)poll{
    if(![self current]||self.busy||!self.requestID)return;
    CFTimeInterval now=CACurrentMediaTime();
    BOOL active=self.foreground?self.foreground():UIApplication.sharedApplication.applicationState==UIApplicationStateActive;
    if(!active){if(!self.paused)self.paused=now;[self later:2];return;}
    if(self.paused){self.deadline+=now-self.paused;self.paused=0;}
    if(now>self.deadline){[self fail:NO];return;}
    __weak typeof(self) weak=self;
    [self request:[@"/v1/characters/"stringByAppendingString:self.requestID]body:nil completion:^(NSDictionary *json,NSInteger code,NSInteger retry){
        KNTTransport *strong=weak;if(![strong current])return;
        if(code!=200||!json){
            if((code==0||code==408||code==429||code>=500)&&strong.transientAttempts<2){strong.transientAttempts++;[strong later:MAX(retry,2*strong.transientAttempts)];}
            else [strong fail:NO];return;
        }
        strong.transientAttempts=0;NSString *state=json[@"state"];
        if(![state isKindOfClass:NSString.class]||![@[@"queued",@"running",@"ready",@"failed"]containsObject:state]){[strong fail:YES];return;}
        if(json[@"statsPending"]&&(![json[@"statsPending"]isKindOfClass:NSNumber.class]||CFGetTypeID((__bridge CFTypeRef)json[@"statsPending"])!=CFBooleanGetTypeID())){[strong fail:YES];return;}
        if(![state isEqual:strong.diagnosticLastState]){strong.diagnosticLastState=state;KDGEvent(@"transport.state",@"info",@{@"state":state,@"player_id":strong.uid});}
        NSDictionary *profile=json[@"profile"];
        if(profile){
            if(![profile isKindOfClass:NSDictionary.class]||![profile[@"uid"]isEqual:strong.uid]){[strong fail:YES];return;}
            NSNumber *partial=@([json[@"statsPending"]boolValue]);
            if(![profile isEqual:strong.lastProfile]||![partial isEqual:strong.lastPartial]){
                KDGEvent(@"statistics.state",@"info",@{@"player_id":strong.uid,@"available":@([partial boolValue]?0:1)});
                strong.lastProfile=profile.copy;strong.lastPartial=partial;NSMutableDictionary *event=profile.mutableCopy;event[@"kind"]=@"profile";event[@"partial"]=partial;event[@"count"]=@([profile[@"items"]isKindOfClass:NSArray.class]?[profile[@"items"]count]:0);strong.event(event);
            }
        }
        if(![strong current])return;
        NSDictionary *model=json[@"model"];
        if(model){
            if(![model isKindOfClass:NSDictionary.class]||![model[@"url"]isKindOfClass:NSString.class]||![model[@"sha256"]isKindOfClass:NSString.class]||![model[@"pieces"]isKindOfClass:NSNumber.class]||[model[@"pieces"]integerValue]<1||[model[@"url"]rangeOfString:@"^/v1/characters/[A-Za-z0-9_-]{32}/model\\.glb$"options:NSRegularExpressionSearch].location==NSNotFound||[model[@"sha256"]rangeOfString:@"^[0-9a-f]{64}$"options:NSRegularExpressionSearch].location==NSNotFound){[strong fail:YES];return;}
            NSString *identity=[model[@"url"]stringByAppendingString:model[@"sha256"]];
            if(![strong.lastModel isEqual:identity]){strong.lastModel=identity;strong.hasModel=YES;NSMutableDictionary *event=model.mutableCopy;event[@"kind"]=@"model";event[@"uid"]=strong.uid;strong.event(event);}
        }
        if(![strong current])return;
        if([state isEqual:@"failed"]){[strong fail:YES];return;}
        if([state isEqual:@"ready"]&&![json[@"statsPending"]boolValue]){if(!strong.hasModel)[strong fail:YES];else [strong cancel];return;}
        [strong later:strong.hasModel?2:1];
    }];
}
@end
