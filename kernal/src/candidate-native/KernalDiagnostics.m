// Typed application diagnostics. Never accepts UI text, URLs, credentials or PINs.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <MetricKit/MetricKit.h>
#import <Security/Security.h>
#import <CommonCrypto/CommonDigest.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <sys/stat.h>
#import <fcntl.h>
#import <unistd.h>
#ifndef KDG_APP_VARIANT
#define KDG_APP_VARIANT @"ios27"
#endif

static NSString *KDGHash(NSData *data){unsigned char d[CC_SHA256_DIGEST_LENGTH];CC_SHA256(data.bytes,(CC_LONG)data.length,d);NSMutableString *s=NSMutableString.new;for(int i=0;i<32;i++)[s appendFormat:@"%02x",d[i]];return s;}
static NSData *KDGDecode(NSString *value){if(![value isKindOfClass:NSString.class])return nil;NSString *s=[[value stringByReplacingOccurrencesOfString:@"-" withString:@"+"]stringByReplacingOccurrencesOfString:@"_" withString:@"/"];while(s.length%4)s=[s stringByAppendingString:@"="];return [[NSData alloc]initWithBase64EncodedString:s options:0];}
static BOOL KDGInteger(id value){return [value isKindOfClass:NSNumber.class]&&CFGetTypeID((__bridge CFTypeRef)value)!=CFBooleanGetTypeID()&&isfinite([value doubleValue])&&fabs([value doubleValue])<=9007199254740991.0&&[value doubleValue]==[value longLongValue];}

static BOOL KDGIdentifier(id value);
static NSDictionary *KDGDeviceContext(void);
static NSDictionary *KDGErrorAttrs(NSError *error);
static void KDGInstallDetailHooks(void);
static void KDGRunOperation(id,SEL,void(^)(BOOL,NSString *),BOOL);

static BOOL KDGAttrs(NSDictionary *attrs){
 if(![attrs isKindOfClass:NSDictionary.class]||attrs.count>24)return NO;
 NSDictionary *enums=@{@"outcome":@[@"start",@"ok",@"failed",@"cancelled",@"blocked",@"ignored",@"unknown",@"pending"],@"area":@[@"basic",@"ios",@"status",@"recargas",@"aim",@"menu",@"weapon",@"head",@"neck",@"chest",@"pairing",@"update",@"integrity",@"diagnostics",@"unknown"],@"phase":@[@"start",@"finish",@"request",@"response",@"cache",@"download",@"validate",@"render",@"fallback",@"foreground",@"background",@"unknown"],@"source":@[@"native",@"web",@"cache",@"server",@"unknown"],@"slot":@[@"HEAD",@"TOP",@"PANTS",@"SHOES",@"AVATAR",@"BANNER"],@"state":@[@"queued",@"running",@"ready",@"failed"]};
 NSSet *ints=[NSSet setWithArray:@[@"duration_ms",@"status",@"code",@"bytes",@"count",@"lost",@"generation",@"option",@"tag",@"available",@"revision",@"expected",@"actual",@"flags",@"offset",@"sample",@"signal",@"exception",@"period_begin",@"period_end"]];
 NSDictionary *detailEnums=@{@"operation":@[@"activation",@"deactivation",@"cache.apply",@"shader.apply",@"game.open",@"guard.begin",@"guard.save",@"guard.finish",@"asset.backup",@"asset.replace",@"asset.restore",@"asset.verify",@"asset.version",@"asset.hash",@"container.resolve",@"container.error",@"selection.body",@"selection.weapon",@"selection.reset",@"unknown"],@"step":@[@"begin",@"end",@"callback",@"invoke",@"prepare",@"validate",@"resolve",@"backup",@"replace",@"verify",@"restore",@"persist",@"preflight",@"exception",@"timeout",@"unknown"],@"cause_code":@[@"NONE",@"ORDER_REJECTED",@"UPDATE_REQUIRED",@"WEAPONS_DISABLED",@"NOTHING_SELECTED",@"BUSY",@"ROUTE_VALIDATION_FAILED",@"CONTAINER_UNAVAILABLE",@"DIRECTORY_CREATE_FAILED",@"GAME_OPEN_FAILED",@"RESOURCE_MISSING",@"BACKUP_MISSING",@"HASH_MISMATCH",@"NETWORK_TIMEOUT",@"NETWORK_CANCELLED",@"NETWORK_OFFLINE",@"NETWORK_TLS",@"HTTP_ERROR",@"URL_ERROR",@"COCOA_ERROR",@"POSIX_ERROR",@"OSSTATUS_ERROR",@"UNCLASSIFIED_NATIVE_FAILURE",@"CALLBACK_TIMEOUT",@"NO_ERROR_OBJECT",@"HOOK_UNAVAILABLE",@"UNTRUSTED_REDIRECT",@"RESPONSE_INVALID",@"SESSION_COOKIE_MISSING",@"WEB_OPEN_TIMEOUT",@"WEB_NOT_READY",@"JS_ERROR",@"INPUT_INVALID",@"INPUT_UNCHANGED",@"SYNC_MODULE_FAILURE",@"CALLBACK_ABI_UNAVAILABLE",@"BONJOUR_ERROR",@"NEVPN_ERROR",@"ASSET_CACHE_INVALID",@"ASSET_CONFIG_INVALID",@"ASSET_DOWNLOAD_FAILED",@"ASSET_STORAGE_UNAVAILABLE",@"ASSET_UNSAFE_STATE",@"ASSET_BUNDLE_REJECTED"],@"error_domain":@[@"none",@"NSCocoaErrorDomain",@"NSPOSIXErrorDomain",@"NSOSStatusErrorDomain",@"NSURLErrorDomain",@"KERNAL.Routes",@"KERNAL.WeaponControl",@"other",@"NEVPNErrorDomain",@"NSNetServicesErrorDomain"],@"underlying_domain":@[@"none",@"NSCocoaErrorDomain",@"NSPOSIXErrorDomain",@"NSOSStatusErrorDomain",@"NSURLErrorDomain",@"KERNAL.Routes",@"KERNAL.WeaponControl",@"other",@"NEVPNErrorDomain",@"NSNetServicesErrorDomain"],@"before_state":@[@"active",@"inactive",@"activating",@"deactivating",@"uncertain",@"unavailable",@"unknown"],@"after_state":@[@"active",@"inactive",@"activating",@"deactivating",@"uncertain",@"unavailable",@"unknown"],@"gesture":@[@"began",@"moved",@"ended",@"cancelled"],@"field":@[@"player_id",@"redacted"],@"file_role":@[@"shaders",@"cache_res",@"activation_state",@"bundled_resource",@"unknown"],@"network_protocol":@[@"h2",@"h3",@"http/1.1",@"http/1.0",@"unknown"],@"asset_slot":@[@"head",@"neck",@"chest",@"weapon_1",@"weapon_3",@"weapon_4",@"weapon_5",@"weapon_6",@"weapon_7"]};NSSet *detailInts=[NSSet setWithArray:@[@"underlying_code",@"errno_observed",@"late",@"selected",@"has_selection",@"cache_selected",@"weapon_selected",@"busy",@"weapons_enabled",@"enabled",@"length",@"valid",@"redacted",@"x",@"y",@"moves",@"coalesced_count",@"low_power",@"thermal_state",@"available_disk_mb",@"physical_memory_mb",@"os_major",@"os_minor",@"os_patch",@"hooked",@"expected_hooks",@"redirects",@"task_id",@"fetch_ms",@"dns_ms",@"connect_ms",@"tls_ms",@"request_ms",@"response_ms",@"reused_connection",@"redirect_count",@"loss_count",@"pending_count",@"state_saved",@"callback_count",@"step_number",@"line",@"column",@"observed_ms",@"observed_uptime_ms",@"asset_generation",@"pending_generation",@"attempt",@"manager_status",@"deadline_ms",@"wait_ms",@"port",@"domain_code"]],*identifiers=[NSSet setWithArray:@[@"component",@"method",@"screen",@"control",@"failure_method"]],*uuids=[NSSet setWithArray:@[@"operation_id",@"parent_id"]];
 for(id key in attrs){if([@[@"diagnostic_key",@"diagnostic_state",@"diagnostic_code"]containsObject:key]){id v=attrs[key];if(![v isKindOfClass:NSString.class]||[v rangeOfString:@"^[A-Z_][A-Z0-9_]{0,63}$"options:NSRegularExpressionSearch].location==NSNotFound||[v rangeOfString:@"^[A-F0-9]{24,}$"options:NSRegularExpressionSearch].location!=NSNotFound)return NO;}else if([key isEqual:@"asset_sha256"]){id v=attrs[key];if(![v isKindOfClass:NSString.class]||[v rangeOfString:@"^[a-f0-9]{64}$"options:NSRegularExpressionSearch].location==NSNotFound)return NO;}else if(detailEnums[key]){if(![detailEnums[key]containsObject:attrs[key]])return NO;}else if([detailInts containsObject:key]){if(!KDGInteger(attrs[key]))return NO;}else if([identifiers containsObject:key]){if(!KDGIdentifier(attrs[key]))return NO;}else if([uuids containsObject:key]){if(![attrs[key]isKindOfClass:NSString.class]||![[NSUUID alloc]initWithUUIDString:attrs[key]])return NO;}else if([key isEqual:@"player_id"]){id v=attrs[key];if(![v isKindOfClass:NSString.class]||[v length]<1||[v length]>20||[v rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet].location!=NSNotFound)return NO;}else if([key isEqual:@"image_uuid"]){if(![attrs[key]isKindOfClass:NSString.class]||![[NSUUID alloc]initWithUUIDString:attrs[key]])return NO;}else if(enums[key]){if(![enums[key]containsObject:attrs[key]])return NO;}else if(![ints containsObject:key]||!KDGInteger(attrs[key]))return NO;}return YES;
}
static NSSet *KDGNames(void){static NSSet *v;static dispatch_once_t once;dispatch_once(&once,^{v=[NSSet setWithArray:@[@"session.start",@"session.foreground",@"session.background",@"session.previous_incomplete",@"ui.action",@"ui.tab",@"ui.screen",@"activation.start",@"activation.result",@"deactivation.start",@"deactivation.result",@"weapon.selection",@"weapon.blocked",@"weapon.apply",@"weapon.result",@"weapon.restore",@"policy.accept",@"policy.reject",@"policy.transport",@"weapon.policy",@"integrity.result",@"network.request",@"network.result",@"character.request",@"character.result",@"character.fallback",@"recargas.open",@"recargas.navigation",@"recargas.result",@"pairing.state",@"pairing.settings",@"pairing.island",@"routes.result",@"diagnostics.loss",@"diagnostics.recovered",@"diagnostics.coverage",@"profile.result",@"statistics.state",@"clothing.result",@"transport.state",@"pairing.steps",@"system.crash",@"system.hang",@"system.cpu",@"system.disk",@"system.metrics",@"crash.frame",@"device.context",@"operation.begin",@"operation.step",@"operation.result",@"operation.error",@"guard.transition",@"asset.result",@"container.result",@"selection.change",@"ui.touch",@"ui.control",@"ui.presentation",@"input.change",@"network.redirect",@"network.metrics",@"diagnostics.callback_timeout",@"diagnostics.hook",@"diagnostics.queue_recovered",@"pairing.step",@"sync.run",@"sync.diagnostic",@"sync.call",@"sync.callback",@"sync.state",@"sync.result",@"sync.step",@"sync.wait",@"sync.coverage",@"asset.policy",@"asset.download",@"asset.validate",@"asset.commit",@"asset.fallback",@"asset.source"]];});return v;}
static BOOL KDGWrite(NSString *path,NSData *data){
 if(!data||data.length>262144)return NO;NSString *tmp=[path.stringByDeletingLastPathComponent stringByAppendingPathComponent:[@".diag-" stringByAppendingString:NSUUID.UUID.UUIDString]];
 int fd=open(tmp.fileSystemRepresentation,O_CREAT|O_EXCL|O_NOFOLLOW|O_WRONLY,0600);if(fd<0)return NO;
 NSUInteger at=0;BOOL ok=YES;while(at<data.length){ssize_t n=write(fd,(const char *)data.bytes+at,data.length-at);if(n<0&&errno==EINTR)continue;if(n<=0){ok=NO;break;}at+=(NSUInteger)n;}
 if(ok&&fsync(fd))ok=NO;if(close(fd))ok=NO;
 if(ok)ok=[NSFileManager.defaultManager setAttributes:@{NSFileProtectionKey:NSFileProtectionComplete}ofItemAtPath:tmp error:nil];
 if(ok&&rename(tmp.fileSystemRepresentation,path.fileSystemRepresentation))ok=NO;if(!ok)unlink(tmp.fileSystemRepresentation);
 if(ok){int d=open(path.stringByDeletingLastPathComponent.fileSystemRepresentation,O_RDONLY|O_DIRECTORY|O_NOFOLLOW);if(d>=0){fsync(d);close(d);}}
 return ok;
}
static NSDictionary *KDGRead(NSString *path,NSUInteger maximum){struct stat st;if(lstat(path.fileSystemRepresentation,&st)||!S_ISREG(st.st_mode)||st.st_size<=0||st.st_size>maximum)return nil;NSData *data=[NSData dataWithContentsOfFile:path];id value=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:nil]:nil;return [value isKindOfClass:NSDictionary.class]?value:nil;}

@interface KDGRecorder:NSObject<NSURLSessionDataDelegate>
@property(nonatomic,strong)dispatch_queue_t queue;
@property(nonatomic,copy)NSString *directory,*stream,*session;
@property(nonatomic,strong)NSMutableDictionary *state;
@property(nonatomic,strong)NSDictionary *config,*policy,*pending,*context;
@property(nonatomic,strong)NSMutableArray *early;
@property(nonatomic,strong)NSData *pendingBytes;
@property(nonatomic,strong)NSURLSession *transport;
@property(nonatomic,strong)NSURLSessionDataTask *task;
@property(nonatomic,strong)NSMutableData *response;
@property(nonatomic)NSInteger responseStatus,failures;
@property(nonatomic)NSTimeInterval lastUpload,nextUpload,lastScheduled,retryAfter;
@property(nonatomic)BOOL ready,inflight;
@property(nonatomic)unsigned long long approximateBytes;
@property(nonatomic)NSUInteger eventsSinceTrim;
@property(nonatomic)NSTimeInterval lastTrim;
@property(nonatomic,strong)NSTimer *timer;
+(instancetype)shared;
-(void)event:(NSString *)name level:(NSString *)level attrs:(NSDictionary *)attrs;
-(void)pump;
@end
@implementation KDGRecorder
+(instancetype)shared{static KDGRecorder *r;static dispatch_once_t once;dispatch_once(&once,^{r=self.new;r.queue=dispatch_queue_create("com.kernal.diagnostics.serial",DISPATCH_QUEUE_SERIAL);r.session=NSUUID.UUID.UUIDString.lowercaseString;});return r;}
-(NSString *)file:(NSString *)name{return [self.directory stringByAppendingPathComponent:name];}
-(BOOL)saveState{return KDGWrite([self file:@"state.json"],[NSJSONSerialization dataWithJSONObject:self.state options:NSJSONWritingSortedKeys error:nil]);}
-(void)initializeFiles{
 if(self.ready||!self.config)return;
 NSString *support=NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,NSUserDomainMask,YES).firstObject;
 self.directory=[support stringByAppendingPathComponent:@"KERNAL/Diagnostics-v1"];
 if(![NSFileManager.defaultManager createDirectoryAtPath:self.directory withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700,NSFileProtectionKey:NSFileProtectionComplete}error:nil])return;
 struct stat st;if(lstat(self.directory.fileSystemRepresentation,&st)||!S_ISDIR(st.st_mode))return;
 [[NSURL fileURLWithPath:self.directory]setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
 NSDictionary *old=KDGRead([self file:@"state.json"],4096);self.state=[old mutableCopy];
 if(![self.state[@"stream"]isKindOfClass:NSString.class]||![[NSUUID alloc]initWithUUIDString:self.state[@"stream"]]||!KDGInteger(self.state[@"next"])||[self.state[@"next"]longLongValue]<1)self.state=[@{@"stream":NSUUID.UUID.UUIDString.lowercaseString,@"next":@1,@"lost":@0,@"active":@NO}mutableCopy];
 self.stream=self.state[@"stream"];self.ready=YES;
 BOOL incomplete=[self.state[@"active"]boolValue];self.state[@"active"]=@YES;[self saveState];
 self.context=KDGDeviceContext();
 [self event:@"session.start"level:@"info"attrs:@{}];
 [self event:@"device.context"level:@"info"attrs:@{@"low_power":@(NSProcessInfo.processInfo.isLowPowerModeEnabled?1:0),@"thermal_state":@(NSProcessInfo.processInfo.thermalState),@"physical_memory_mb":@(NSProcessInfo.processInfo.physicalMemory/1048576)}];if(incomplete)[self event:@"session.previous_incomplete"level:@"warning"attrs:@{@"outcome":@"unknown"}];
 [self event:@"diagnostics.coverage"level:@"info"attrs:@{@"flags":@1}];
}
-(NSArray<NSString *> *)files{return [[[NSFileManager.defaultManager contentsOfDirectoryAtPath:self.directory error:nil]filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *n,NSDictionary *bindings){return n.length==26&&[n hasPrefix:@"event-"]&&[n hasSuffix:@".json"];}]] sortedArrayUsingSelector:@selector(compare:)];}
-(void)event:(NSString *)name level:(NSString *)level attrs:(NSDictionary *)attrs{
 if(!self.ready||!self.config||![KDGNames()containsObject:name]||![@[@"info",@"warning",@"error"]containsObject:level]||!KDGAttrs(attrs))return;
 long long seq=[self.state[@"next"]longLongValue];if(seq>=9007199254740000LL)return;
 self.state[@"next"]=@(seq+1);if(![self saveState])return;
 NSDictionary *event=@{@"seq":@(seq),@"time_ms":@((long long)(NSDate.date.timeIntervalSince1970*1000)),@"uptime_ms":@((long long)(NSProcessInfo.processInfo.systemUptime*1000)),@"name":name,@"level":level,@"attrs":attrs};
 NSDictionary *record=@{@"stream":self.stream,@"session":self.session,@"revision":self.config[@"revision"],@"variant":self.config[@"appVariant"],@"context":self.context?:KDGDeviceContext(),@"event":event};NSData *data=[NSJSONSerialization dataWithJSONObject:record options:NSJSONWritingSortedKeys error:nil];
 if(data.length>4096||!KDGWrite([self file:[NSString stringWithFormat:@"event-%015lld.json",seq]],data)){self.state[@"lost"]=@([self.state[@"lost"]longLongValue]+1);[self saveState];return;}
 self.approximateBytes+=data.length;self.eventsSinceTrim++;
 if(self.approximateBytes>20*1024*1024||(self.eventsSinceTrim>=200&&NSProcessInfo.processInfo.systemUptime-self.lastTrim>10))[self trim];
 if([level isEqual:@"error"]){NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;self.nextUpload=MAX(self.lastUpload+15,MIN(self.nextUpload>0?self.nextUpload:now+5,now+5));dispatch_after(dispatch_time(DISPATCH_TIME_NOW,5*NSEC_PER_SEC),self.queue,^{[self pump];});}
}
-(void)trim{
 NSArray *files=[self files];unsigned long long total=self.pendingBytes.length;NSMutableArray *records=NSMutableArray.new;
 for(NSString *name in files){NSString *path=[self file:name];struct stat st;if(lstat(path.fileSystemRepresentation,&st)||!S_ISREG(st.st_mode))continue;total+=st.st_size;[records addObject:@{@"name":name,@"size":@(st.st_size)}];}
 long long lost=0;NSTimeInterval now=NSDate.date.timeIntervalSince1970;
 for(NSDictionary *entry in records){NSString *path=[self file:entry[@"name"]];NSDictionary *record=KDGRead(path,4096),*event=record[@"event"];long long seq=[event[@"seq"]longLongValue];
  BOOL protected=self.pending&&[record[@"stream"]isEqual:self.pending[@"stream"]]&&seq>=[self.pending[@"first"]longLongValue]&&seq<=[self.pending[@"last"]longLongValue];
  BOOL critical=[event[@"level"]isEqual:@"error"],expired=now-[event[@"time_ms"]doubleValue]/1000>7*86400;
 if(!protected&&(expired||total>(critical?25:20)*1024*1024||records.count-(NSUInteger)lost>10000)){if(unlink(path.fileSystemRepresentation)==0){total-=[entry[@"size"]unsignedLongLongValue];lost++;}}
 }
 self.approximateBytes=total;self.eventsSinceTrim=0;self.lastTrim=NSProcessInfo.processInfo.systemUptime;
 if(lost){self.state[@"lost"]=@([self.state[@"lost"]longLongValue]+lost);[self saveState];}
}
-(BOOL)makeBatch{
 NSString *path=[self file:@"pending.json"];NSDictionary *pending=KDGRead(path,262144);
 if(pending){NSData *bytes=[NSData dataWithContentsOfFile:path];if(![pending[@"client"]isEqual:self.config[@"client"]]||![pending[@"variant"]isEqual:self.config[@"appVariant"]]||![pending[@"events"]isKindOfClass:NSArray.class])return NO;self.pending=pending;self.pendingBytes=bytes;return YES;}
 if([NSFileManager.defaultManager fileExistsAtPath:path])return NO; // preserve a corrupt receipt for diagnosis; never invent its ACK
 NSMutableArray *events=NSMutableArray.new;NSString *stream=nil,*session=nil,*variant=nil;NSNumber *revision=nil;NSDictionary *context=nil;long long first=0,last=0;NSUInteger bytes=1024;
 for(NSString *name in [self files]){NSDictionary *record=KDGRead([self file:name],4096),*event=record[@"event"];if(!record||!event)continue;
  if(!events.count){stream=record[@"stream"];session=record[@"session"];revision=record[@"revision"];variant=record[@"variant"];context=record[@"context"];first=[event[@"seq"]longLongValue];}
  else if(![record[@"stream"]isEqual:stream]||![record[@"session"]isEqual:session]||![record[@"revision"]isEqual:revision]||![record[@"variant"]isEqual:variant]||[event[@"seq"]longLongValue]!=last+1||!((!context&&!record[@"context"])||[context isEqual:record[@"context"]]))break;
  NSUInteger size=[NSJSONSerialization dataWithJSONObject:event options:0 error:nil].length;if(events.count>=200||bytes+size>240000)break;
  [events addObject:event];last=[event[@"seq"]longLongValue];bytes+=size;
 }
 if(!events.count)return NO;
 if(!revision||!variant)return NO;
 NSMutableDictionary *batch=[@{@"schema":context?@2:@1,@"client":self.config[@"client"],@"revision":revision,@"variant":variant,@"stream":stream,@"session":session,@"batch":NSUUID.UUID.UUIDString.lowercaseString,@"first":@(first),@"last":@(last),@"events":events}mutableCopy];if(context)batch[@"context"]=context;
 NSData *data=[NSJSONSerialization dataWithJSONObject:batch options:NSJSONWritingSortedKeys error:nil];if(!KDGWrite(path,data))return NO;self.pending=batch;self.pendingBytes=data;return YES;
}
-(void)pump{
 NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
 if(!self.ready||!self.config||![self.policy[@"enabled"]isEqual:@YES]||self.inflight||now<self.nextUpload||now-self.lastUpload<15)return;
 long long lost=[self.state[@"lost"]longLongValue];if(lost>[self.state[@"reported_lost"]longLongValue]){self.state[@"reported_lost"]=@(lost);[self saveState];[self event:@"diagnostics.loss"level:@"warning"attrs:@{@"lost":@(lost)}];}
 if(![self makeBatch])return;
 NSURLSessionConfiguration *cfg=NSURLSessionConfiguration.ephemeralSessionConfiguration;cfg.URLCache=nil;cfg.HTTPCookieStorage=nil;cfg.URLCredentialStorage=nil;cfg.HTTPShouldSetCookies=NO;cfg.timeoutIntervalForRequest=15;cfg.timeoutIntervalForResource=20;
 self.transport=[NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:nil];
 NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://kernal-diagnostics.breiner14ramirez.workers.dev/v1/batches"]];request.HTTPMethod=@"POST";request.HTTPBody=self.pendingBytes;
 [request setValue:@"application/json"forHTTPHeaderField:@"Content-Type"];[request setValue:[@"Bearer "stringByAppendingString:self.config[@"credential"]]forHTTPHeaderField:@"Authorization"];
 self.inflight=YES;self.responseStatus=0;self.retryAfter=0;self.response=NSMutableData.new;self.lastUpload=now;self.task=[self.transport dataTaskWithRequest:request];[self.task resume];
}
-(BOOL)validAck:(NSData *)data{
 if(!data||data.length>16384)return NO;NSDictionary *envelope=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
 if(![envelope isKindOfClass:NSDictionary.class]||![envelope[@"kid"]isEqual:self.policy[@"kid"]]||![envelope[@"signature_algorithm"]isEqual:@"ECDSA_P256_SHA256_DER"]||![envelope[@"payload"]isKindOfClass:NSString.class]||[envelope[@"payload"]length]>12000)return NO;
 NSData *publicBytes=KDGDecode(self.policy[@"public_key"]),*signature=KDGDecode(envelope[@"signature"]),*decoded=KDGDecode(envelope[@"payload"]);if(publicBytes.length!=65||signature.length<8||signature.length>80||!decoded)return NO;
 SecKeyRef key=SecKeyCreateWithData((__bridge CFDataRef)publicBytes,(__bridge CFDictionaryRef)@{(__bridge id)kSecAttrKeyType:(__bridge id)kSecAttrKeyTypeECSECPrimeRandom,(__bridge id)kSecAttrKeyClass:(__bridge id)kSecAttrKeyClassPublic,(__bridge id)kSecAttrKeySizeInBits:@256},NULL);if(!key)return NO;
 BOOL okay=SecKeyVerifySignature(key,kSecKeyAlgorithmECDSASignatureMessageX962SHA256,(__bridge CFDataRef)[envelope[@"payload"]dataUsingEncoding:NSUTF8StringEncoding],(__bridge CFDataRef)signature,NULL);CFRelease(key);if(!okay)return NO;
 NSDictionary *body=[NSJSONSerialization JSONObjectWithData:decoded options:0 error:nil];if(![body isKindOfClass:NSDictionary.class]||![body[@"schema"]isEqual:@1]||![body[@"kind"]isEqual:@"diagnostic_ack"]||![body[@"sha256"]isEqual:KDGHash(self.pendingBytes)]||![body[@"count"]isEqual:@([self.pending[@"events"]count])])return NO;
 for(NSString *field in @[@"client",@"revision",@"stream",@"session",@"batch",@"first",@"last"])if(![body[field]isEqual:self.pending[field]])return NO;
 return YES;
}
-(void)urlSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void(^)(NSURLRequest *))handler{handler(nil);}
-(void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void(^)(NSURLRequest *))handler{handler(nil);}
-(void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveResponse:(NSURLResponse *)response completionHandler:(void(^)(NSURLSessionResponseDisposition))handler{
 NSInteger status=[response isKindOfClass:NSHTTPURLResponse.class]?[(NSHTTPURLResponse *)response statusCode]:0;
 NSString *retry=[response isKindOfClass:NSHTTPURLResponse.class]?[(NSHTTPURLResponse *)response allHeaderFields][@"Retry-After"]:nil;
 dispatch_async(self.queue,^{self.responseStatus=status;self.retryAfter=MIN(3600,MAX(0,[retry doubleValue]));});handler(response.expectedContentLength>16384?NSURLSessionResponseCancel:NSURLSessionResponseAllow);
}
-(void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data{dispatch_async(self.queue,^{if(self.response.length+data.length>16384){[task cancel];return;}[self.response appendData:data];});}
-(void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error{
 dispatch_async(self.queue,^{
  BOOL okay=!error&&self.responseStatus==200&&[self validAck:self.response];
  if(okay){
   // Remove only event files covered by the durably ACKed immutable batch.
   for(NSDictionary *event in self.pending[@"events"]){NSString *path=[self file:[NSString stringWithFormat:@"event-%015lld.json",[event[@"seq"]longLongValue]]];NSDictionary *record=KDGRead(path,4096);if([record[@"stream"]isEqual:self.pending[@"stream"]]&&[record[@"session"]isEqual:self.pending[@"session"]])unlink(path.fileSystemRepresentation);}
   if(unlink([self file:@"pending.json"].fileSystemRepresentation)==0){self.pending=nil;self.pendingBytes=nil;self.failures=0;}
  }else self.failures=MIN(self.failures+1,5);
  self.inflight=NO;self.task=nil;self.response=nil;[session finishTasksAndInvalidate];self.transport=nil;
  NSInteger backoffs[]={15,60,300,900,3600};self.nextUpload=NSProcessInfo.processInfo.systemUptime+MAX(self.retryAfter,okay?60:backoffs[MAX(0,self.failures-1)])+arc4random_uniform(6);
  if(NSProcessInfo.processInfo.systemUptime-self.lastTrim>3600)[self trim];
 });
}
@end
static void KDGEvent(NSString *name,NSString *level,NSDictionary *attrs){if(![KDGNames()containsObject:name]||!KDGAttrs(attrs))return;NSDictionary *captured=attrs.copy;KDGRecorder *r=KDGRecorder.shared;long long observed=(long long)(NSDate.date.timeIntervalSince1970*1000),uptime=(long long)(NSProcessInfo.processInfo.systemUptime*1000);dispatch_async(r.queue,^{if(!r.config){if(!r.early)r.early=NSMutableArray.new;if(r.early.count<200){NSMutableDictionary *a=[captured mutableCopy];a[@"observed_ms"]=@(observed);a[@"observed_uptime_ms"]=@(uptime);[r.early addObject:@{@"name":name,@"level":level,@"attrs":a}];}return;}[r initializeFiles];[r event:name level:level attrs:captured];});}
static void KDGInstallMetrics(void);
static void KDGConfigure(NSDictionary *config){KDGRecorder *r=KDGRecorder.shared;dispatch_async(r.queue,^{if(config){NSMutableDictionary *value=[config mutableCopy];value[@"appVariant"]=KDG_APP_VARIANT;r.config=value.copy;}[r initializeFiles];NSArray *early=r.early.copy;r.early=nil;for(NSDictionary *e in early)[r event:e[@"name"]level:e[@"level"]attrs:e[@"attrs"]];});
 static dispatch_once_t once;dispatch_once(&once,^{dispatch_async(dispatch_get_main_queue(),^{
  KDGInstallMetrics();KDGInstallDetailHooks();
  r.timer=[NSTimer scheduledTimerWithTimeInterval:60 repeats:YES block:^(NSTimer *timer){if(UIApplication.sharedApplication.applicationState==UIApplicationStateActive)dispatch_async(r.queue,^{[r pump];});}];
  [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){KDGEvent(@"session.foreground",@"info",@{});dispatch_async(r.queue,^{r.state[@"active"]=@YES;[r saveState];[r pump];});}];
  [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){KDGEvent(@"session.background",@"info",@{});dispatch_async(r.queue,^{r.state[@"active"]=@NO;[r saveState];});}];
 });});
}
static void KDGAcceptTrustedPolicy(NSDictionary *policy){
 NSDictionary *value=policy[@"diagnostics"];if(![value isKindOfClass:NSDictionary.class]||![value[@"schema"]isEqual:@1])return;
 if(![value[@"enabled"]isEqual:@YES]){KDGRecorder *r=KDGRecorder.shared;dispatch_async(r.queue,^{r.policy=nil;});return;}
 if(![value[@"origin"]isEqual:@"https://kernal-diagnostics.breiner14ramirez.workers.dev"]||KDGDecode(value[@"public_key"]).length!=65||![value[@"kid"]isKindOfClass:NSString.class]||[value[@"kid"]length]!=64)return;
 KDGRecorder *r=KDGRecorder.shared;dispatch_async(r.queue,^{r.policy=value.copy;[r pump];});
}
static void(*KDGActivateOriginal)(id,SEL,void(^)(BOOL,NSString *));
static void(*KDGDeactivateOriginal)(id,SEL,void(^)(BOOL,NSString *));
static void KDGActivate(id self,SEL sel,void(^completion)(BOOL,NSString *)){KDGRunOperation(self,sel,completion,YES);}
static void KDGDeactivate(id self,SEL sel,void(^completion)(BOOL,NSString *)){KDGRunOperation(self,sel,completion,NO);}
static void KDGInstallActions(void){
 static BOOL done=NO;if(done){KDGInstallDetailHooks();return;}Class cls=NSClassFromString(@"ActionManager");Method a=class_getInstanceMethod(cls,NSSelectorFromString(@"activateWithCompletion:")),d=class_getInstanceMethod(cls,NSSelectorFromString(@"restoreOriginalsWithCompletion:"));
 if(!a||!d||method_getNumberOfArguments(a)!=3||method_getNumberOfArguments(d)!=3)return;
 for(NSValue *v in @[[NSValue valueWithPointer:a],[NSValue valueWithPointer:d]]){Method m=v.pointerValue;char *arg=method_copyArgumentType(m,2),*result=method_copyReturnType(m);BOOL ok=arg&&!strcmp(arg,"@?")&&result&&result[0]=='v';free(arg);free(result);if(!ok)return;}
 KDGActivateOriginal=(void *)method_setImplementation(a,(IMP)KDGActivate);KDGDeactivateOriginal=(void *)method_setImplementation(d,(IMP)KDGDeactivate);done=YES;KDGInstallDetailHooks();
}
static void KDGFrames(id value,NSUInteger depth,NSUInteger *remaining){
 if(depth>16||!*remaining)return;
 if([value isKindOfClass:NSArray.class]){for(id child in value){if(!*remaining)break;KDGFrames(child,depth+1,remaining);}return;}
 if(![value isKindOfClass:NSDictionary.class])return;
 id uuid=value[@"binaryUUID"],offset=value[@"offsetIntoBinaryTextSegment"],sample=value[@"sampleCount"];
 if([uuid isKindOfClass:NSString.class]&&[[NSUUID alloc]initWithUUIDString:uuid]&&KDGInteger(offset)&&[offset longLongValue]>=0){(*remaining)--;KDGEvent(@"crash.frame",@"info",@{@"image_uuid":uuid,@"offset":offset,@"sample":KDGInteger(sample)?sample:@1});}
 for(NSString *field in @[@"callStacks",@"callStackRootFrames",@"subFrames"])if(value[field])KDGFrames(value[field],depth+1,remaining);
}
@interface KDGMetricObserver:NSObject<MXMetricManagerSubscriber> @end
static void KDGCrashFrames(id tree){
 NSArray *stacks=[tree isKindOfClass:NSDictionary.class]?tree[@"callStacks"]:nil;NSMutableArray *attributed=NSMutableArray.new;
 if([stacks isKindOfClass:NSArray.class])for(id stack in stacks)if([stack isKindOfClass:NSDictionary.class]&&[stack[@"threadAttributed"]boolValue])[attributed addObject:stack];
 NSUInteger remaining=attributed.count?128:32;if(attributed.count){for(id stack in attributed)KDGFrames(stack,0,&remaining);}else KDGFrames(tree,0,&remaining);
}
@implementation KDGMetricObserver
-(void)didReceiveMetricPayloads:(NSArray<MXMetricPayload *> *)payloads{
 for(MXMetricPayload *p in [payloads subarrayWithRange:NSMakeRange(0,MIN(payloads.count,7))])KDGEvent(@"system.metrics",@"info",@{@"period_begin":@((long long)p.timeStampBegin.timeIntervalSince1970),@"period_end":@((long long)p.timeStampEnd.timeIntervalSince1970),@"flags":@(p.includesMultipleApplicationVersions?1:0)});
}
-(void)didReceiveDiagnosticPayloads:(NSArray<MXDiagnosticPayload *> *)payloads{
 for(MXDiagnosticPayload *p in [payloads subarrayWithRange:NSMakeRange(0,MIN(payloads.count,7))]){
  KDGRecorder *r=KDGRecorder.shared;dispatch_async(r.queue,^{
   long long begin=(long long)p.timeStampBegin.timeIntervalSince1970,end=(long long)p.timeStampEnd.timeIntervalSince1970;
   NSString *receiptKey=[NSString stringWithFormat:@"%lld:%lld:%lu:%lu:%lu:%lu",begin,end,(unsigned long)p.crashDiagnostics.count,(unsigned long)p.hangDiagnostics.count,(unsigned long)p.cpuExceptionDiagnostics.count,(unsigned long)p.diskWriteExceptionDiagnostics.count];
   NSMutableArray *seen=[r.state[@"metric_receipts"]isKindOfClass:NSArray.class]?[r.state[@"metric_receipts"]mutableCopy]:NSMutableArray.new;if([seen containsObject:receiptKey])return;
   [seen addObject:receiptKey];while(seen.count>20)[seen removeObjectAtIndex:0];r.state[@"metric_receipts"]=seen;[r saveState];
   for(MXCrashDiagnostic *crash in [p.crashDiagnostics subarrayWithRange:NSMakeRange(0,MIN(p.crashDiagnostics.count,8))]){
    KDGEvent(@"system.crash",@"error",@{@"period_begin":@(begin),@"period_end":@(end),@"signal":KDGInteger(crash.signal)?crash.signal:@0,@"exception":KDGInteger(crash.exceptionType)?crash.exceptionType:@0,@"code":KDGInteger(crash.exceptionCode)?crash.exceptionCode:@0});
    NSData *data=[crash.callStackTree JSONRepresentation];if(data.length<262144){id tree=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];KDGCrashFrames(tree);}
   }
   for(MXHangDiagnostic *hang in [p.hangDiagnostics subarrayWithRange:NSMakeRange(0,MIN(p.hangDiagnostics.count,8))]){double ms=[[hang.hangDuration measurementByConvertingToUnit:NSUnitDuration.seconds]doubleValue]*1000;if(isfinite(ms)&&ms>=0&&ms<1e12)KDGEvent(@"system.hang",@"error",@{@"period_begin":@(begin),@"period_end":@(end),@"duration_ms":@((long long)ms)});}
   if(p.cpuExceptionDiagnostics.count)KDGEvent(@"system.cpu",@"warning",@{@"period_begin":@(begin),@"period_end":@(end),@"count":@(p.cpuExceptionDiagnostics.count)});
   if(p.diskWriteExceptionDiagnostics.count)KDGEvent(@"system.disk",@"warning",@{@"period_begin":@(begin),@"period_end":@(end),@"count":@(p.diskWriteExceptionDiagnostics.count)});
  });
 }
}
@end
static void KDGInstallMetrics(void){static KDGMetricObserver *observer;static dispatch_once_t once;dispatch_once(&once,^{observer=KDGMetricObserver.new;[MXMetricManager.sharedManager addSubscriber:observer];});}

#import "KernalDiagnosticsDetail.m"
