#import <Foundation/Foundation.h>
#import <TargetConditionals.h>

// Best-effort, advisory telemetry only. No bans, deletion, account changes,
// device identity claims or policy decisions are performed by this class.
@interface KSSecurityReporter:NSObject<NSURLSessionTaskDelegate>
@property(nonatomic,copy)NSString *path;
@property(nonatomic,strong)NSURLSession *session;
@property(nonatomic)BOOL inFlight;
@property(nonatomic,copy)NSTimeInterval(^clock)(void);
-(instancetype)initWithPath:(NSString *)path;
-(BOOL)report:(NSDictionary *)config bundle:(NSString *)bundle;
-(void)resolved;
@end
@implementation KSSecurityReporter
-(instancetype)initWithPath:(NSString *)path{if((self=[super init])){_path=[path copy];_clock=^{return NSDate.date.timeIntervalSince1970;};}return self;}
-(BOOL)safePath{
    NSFileManager *fm=NSFileManager.defaultManager;
    for(NSString *path in @[self.path.stringByDeletingLastPathComponent,self.path]){
        NSDictionary *a=[fm attributesOfItemAtPath:path error:nil];
        if([a[NSFileType]isEqual:NSFileTypeSymbolicLink])return NO;
    }return YES;
}
-(NSDictionary *)read{
    if(![self safePath])return nil;NSDictionary *attrs=[NSFileManager.defaultManager attributesOfItemAtPath:self.path error:nil];
    if(!attrs||![attrs[NSFileType]isEqual:NSFileTypeRegular]||[attrs[NSFileSize]unsignedLongLongValue]>2048)return nil;
    NSData *data=[NSData dataWithContentsOfFile:self.path];id raw=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:nil]:nil;
    if(![raw isKindOfClass:NSDictionary.class])return nil;NSDictionary *state=raw;
    if(!([state[@"client"]isKindOfClass:NSNumber.class]&&CFGetTypeID((__bridge CFTypeRef)state[@"client"])!=CFBooleanGetTypeID()&&[state[@"client"]integerValue]>=1&&[state[@"client"]integerValue]<=10000000&&[state[@"client"]isEqual:@([state[@"client"]integerValue])])||![state[@"event_id"]isKindOfClass:NSString.class]||![[NSUUID alloc]initWithUUIDString:state[@"event_id"]]||
       ![state[@"revision"]isKindOfClass:NSNumber.class]||![state[@"attempts"]isKindOfClass:NSNumber.class]||[state[@"attempts"]integerValue]<0||[state[@"attempts"]integerValue]>3||
       ![state[@"last_attempt"]isKindOfClass:NSNumber.class]||![@[@"attempted",@"acked",@"resolved"]containsObject:state[@"phase"]])return nil;
    return state;
}
-(BOOL)save:(NSDictionary *)state{
    if(![self safePath])return NO;NSString *dir=self.path.stringByDeletingLastPathComponent;
    if(![NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:nil])return NO;
    NSData *data=[NSJSONSerialization dataWithJSONObject:state options:0 error:nil];if(!data||data.length>2048)return NO;
    NSDataWritingOptions options=NSDataWritingAtomic;
#if TARGET_OS_IOS
    options|=NSDataWritingFileProtectionComplete;
#endif
    if(![data writeToFile:self.path options:options error:nil])return NO;
    if(![NSFileManager.defaultManager setAttributes:@{NSFilePosixPermissions:@0600}ofItemAtPath:self.path error:nil])return NO;
    [[NSURL fileURLWithPath:self.path]setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];return YES;
}
-(void)resolved{
    NSMutableDictionary *state=[[self read]mutableCopy];if(!state||[state[@"phase"]isEqual:@"resolved"])return;
    state[@"phase"]=@"resolved";[self save:state];
}
-(BOOL)report:(NSDictionary *)config bundle:(NSString *)bundle{
    if(self.inFlight||![config isKindOfClass:NSDictionary.class]||!([config[@"client"]isKindOfClass:NSNumber.class]&&CFGetTypeID((__bridge CFTypeRef)config[@"client"])!=CFBooleanGetTypeID()&&[config[@"client"]integerValue]>=1&&[config[@"client"]integerValue]<=10000000&&[config[@"client"]isEqual:@([config[@"client"]integerValue])])||
       CFGetTypeID((__bridge CFTypeRef)config[@"client"])==CFBooleanGetTypeID()||
       ![config[@"bundleIdentifier"]isEqual:bundle]||![config[@"origin"]isEqual:@"https://kernal-app-updates.breiner14ramirez.workers.dev"]||
       ![config[@"credential"]isKindOfClass:NSString.class]||[config[@"credential"]rangeOfString:@"^[A-Za-z0-9_-]{43}$"options:NSRegularExpressionSearch].location==NSNotFound||
       ![config[@"revision"]isKindOfClass:NSNumber.class]||CFGetTypeID((__bridge CFTypeRef)config[@"revision"])==CFBooleanGetTypeID()||
       [config[@"revision"]integerValue]<1||[config[@"revision"]integerValue]>1000000||![config[@"revision"]isEqual:@([config[@"revision"]integerValue])])return NO;
    NSDictionary *old=[self read];BOOL exists=[NSFileManager.defaultManager fileExistsAtPath:self.path];
    if(exists&&!old)return NO;
    BOOL same=old&&[old[@"client"]isEqual:config[@"client"]]&&[old[@"revision"]isEqual:config[@"revision"]]&&![old[@"phase"]isEqual:@"resolved"];
    NSTimeInterval now=self.clock();if(same&&([old[@"phase"]isEqual:@"acked"]||[old[@"attempts"]integerValue]>=3||now-[old[@"last_attempt"]doubleValue]<600))return NO;
    NSString *event=same?old[@"event_id"]:NSUUID.UUID.UUIDString.lowercaseString;
    NSDictionary *state=@{@"client":config[@"client"],@"revision":config[@"revision"],@"event_id":event,@"attempts":@(same?[old[@"attempts"]integerValue]+1:1),@"last_attempt":@(now),@"phase":@"attempted"};
    if(![self save:state])return NO;
    if(!self.session){NSURLSessionConfiguration *c=NSURLSessionConfiguration.ephemeralSessionConfiguration;c.URLCache=nil;c.URLCredentialStorage=nil;c.HTTPCookieStorage=nil;c.HTTPShouldSetCookies=NO;c.timeoutIntervalForRequest=10;c.timeoutIntervalForResource=15;self.session=[NSURLSession sessionWithConfiguration:c delegate:self delegateQueue:nil];}
    // Fixed owner origin. No IP/UDID/file content/paths/licenses are transmitted.
    NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://kernal-app-updates.breiner14ramirez.workers.dev/v1/security/report"]];
    request.HTTPMethod=@"POST";request.HTTPBody=[NSJSONSerialization dataWithJSONObject:@{@"client":config[@"client"],@"current_revision":config[@"revision"],@"event_id":event,@"reason":@"INTEGRITY_FAILURE"}options:0 error:nil];
    [request setValue:@"application/json"forHTTPHeaderField:@"Content-Type"];[request setValue:[@"Bearer "stringByAppendingString:config[@"credential"]]forHTTPHeaderField:@"Authorization"];
    [request setValue:@"KERNAL-Security/1.0"forHTTPHeaderField:@"User-Agent"];self.inFlight=YES;
    [[self.session dataTaskWithRequest:request completionHandler:^(NSData *data,NSURLResponse *response,NSError *error){
        NSInteger status=[response isKindOfClass:NSHTTPURLResponse.class]?[(NSHTTPURLResponse *)response statusCode]:0;
        NSDictionary *reply=!error&&status==200&&data.length>0&&data.length<4096?[NSJSONSerialization JSONObjectWithData:data options:0 error:nil]:nil;
        BOOL ack=[reply isKindOfClass:NSDictionary.class]&&[reply[@"ok"]isEqual:@YES]&&[reply[@"received"]isEqual:@YES]&&[reply[@"event_id"]isEqual:event];
        dispatch_async(dispatch_get_main_queue(),^{self.inFlight=NO;NSMutableDictionary *fresh=[[self read]mutableCopy];
            if(ack&&[fresh[@"client"]isEqual:config[@"client"]]&&[fresh[@"event_id"]isEqual:event]&&![fresh[@"phase"]isEqual:@"resolved"]){fresh[@"phase"]=@"acked";[self save:fresh];}
        });
    }]resume];return YES;
}
-(void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void(^)(NSURLRequest *))completion{completion(nil);}
@end
