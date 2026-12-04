// Authenticated data resources in Application Support. Never changes a bundle,
// destination route, backup, executable, selection or weapon permission.
#import <CommonCrypto/CommonHMAC.h>
#import <dlfcn.h>
#import <TargetConditionals.h>
static NSString *KDGActivationState(void);
static const NSUInteger KRAMax=8*1024*1024,KRAMaxCatalog=32*1024*1024;
static NSArray *KRASlots(void){return @[@"head",@"neck",@"chest",@"weapon_1",@"weapon_3",@"weapon_4",@"weapon_5",@"weapon_6",@"weapon_7"];}
static BOOL KRAHex(id value){return [value isKindOfClass:NSString.class]&&[value rangeOfString:@"^[a-f0-9]{64}$"options:NSRegularExpressionSearch].location!=NSNotFound;}
static NSDictionary *KRABundled(void){return @{@"schema":@1,@"generation":@0,@"updated_at":@0,@"assets":@{}};}
static BOOL KRAManifest(id v){
 if(![v isKindOfClass:NSDictionary.class]||[v count]!=4||![v[@"schema"]isEqual:@1]||!KDGInteger(v[@"generation"])||[v[@"generation"]longLongValue]<0||[v[@"generation"]longLongValue]>1000000000||!KDGInteger(v[@"updated_at"])||[v[@"updated_at"]longLongValue]<0||![v[@"assets"]isKindOfClass:NSDictionary.class]||[v[@"assets"]count]>9)return NO;
 NSUInteger total=0;for(NSString *slot in v[@"assets"]){NSDictionary *a=v[@"assets"][slot];if(![KRASlots()containsObject:slot]||![a isKindOfClass:NSDictionary.class]||a.count!=3||!KRAHex(a[@"sha256"])||!KDGInteger(a[@"size"])||[a[@"size"]longLongValue]<64||[a[@"size"]unsignedLongLongValue]>KRAMax||!KDGInteger(a[@"format"])||![@[@6,@7,@8]containsObject:a[@"format"]])return NO;total+=[a[@"size"]unsignedIntegerValue];}return total<=KRAMaxCatalog;
}
static NSData *KRAMac(NSData *key,NSData *data){unsigned char out[CC_SHA256_DIGEST_LENGTH];CCHmac(kCCHmacAlgSHA256,key.bytes,key.length,data.bytes,data.length,out);return [NSData dataWithBytes:out length:sizeof(out)];}
static BOOL KRAEqual(NSData *a,NSData *b){if(a.length!=32||b.length!=32)return NO;const uint8_t *x=a.bytes,*y=b.bytes;uint8_t diff=0;for(NSUInteger i=0;i<32;i++)diff|=x[i]^y[i];return diff==0;}
static BOOL KRADirectory(NSString *path){
 struct stat s;if(lstat(path.fileSystemRepresentation,&s)==0)return S_ISDIR(s.st_mode)&&!S_ISLNK(s.st_mode);
 if(errno!=ENOENT)return NO;NSString *parent=path.stringByDeletingLastPathComponent;if([parent isEqual:path]||!KRADirectory(parent))return NO;
 return mkdir(path.fileSystemRepresentation,0700)==0||(errno==EEXIST&&lstat(path.fileSystemRepresentation,&s)==0&&S_ISDIR(s.st_mode)&&!S_ISLNK(s.st_mode));
}
static BOOL KRAWrite(NSString *path,NSData *data){
 if(!data||data.length>KRAMax||!KRADirectory(path.stringByDeletingLastPathComponent))return NO;NSString *tmp=[path.stringByDeletingLastPathComponent stringByAppendingPathComponent:[@".asset-"stringByAppendingString:NSUUID.UUID.UUIDString]];int fd=open(tmp.fileSystemRepresentation,O_CREAT|O_EXCL|O_NOFOLLOW|O_WRONLY,0600);if(fd<0)return NO;
 BOOL ok=YES;NSUInteger at=0;while(at<data.length){ssize_t n=write(fd,(const char *)data.bytes+at,data.length-at);if(n<0&&errno==EINTR)continue;if(n<=0){ok=NO;break;}at+=(NSUInteger)n;}if(ok&&fsync(fd))ok=NO;if(close(fd))ok=NO;
#if TARGET_OS_IPHONE
 if(ok)ok=[NSFileManager.defaultManager setAttributes:@{NSFileProtectionKey:NSFileProtectionComplete}ofItemAtPath:tmp error:nil];
#endif
 if(ok&&rename(tmp.fileSystemRepresentation,path.fileSystemRepresentation))ok=NO;if(!ok)unlink(tmp.fileSystemRepresentation);if(ok){int d=open(path.stringByDeletingLastPathComponent.fileSystemRepresentation,O_RDONLY|O_DIRECTORY|O_NOFOLLOW);if(d>=0){fsync(d);close(d);}}return ok;
}
static NSData *KRAKey(NSString *binding){
#ifdef KRA_TESTING
 extern NSData *KRAFixtureKey;return KRAFixtureKey;
#else
 NSMutableDictionary *q=[@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,(__bridge id)kSecAttrService:@"com.kernal.remote-assets",(__bridge id)kSecAttrAccount:binding,(__bridge id)kSecReturnData:@YES}mutableCopy];CFTypeRef value=NULL;OSStatus status=SecItemCopyMatching((__bridge CFDictionaryRef)q,&value);if(status==errSecSuccess){NSData *d=CFBridgingRelease(value);return d.length==32?d:nil;}if(status!=errSecItemNotFound)return nil;
 NSMutableData *data=[NSMutableData dataWithLength:32];if(SecRandomCopyBytes(kSecRandomDefault,32,data.mutableBytes)!=errSecSuccess)return nil;[q removeObjectForKey:(__bridge id)kSecReturnData];q[(__bridge id)kSecValueData]=data;q[(__bridge id)kSecAttrAccessible]=(__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;return SecItemAdd((__bridge CFDictionaryRef)q,NULL)==errSecSuccess?data:nil;
#endif
}
@interface KRAStore:NSObject
@property(nonatomic,strong)NSRecursiveLock *lock;
@property(nonatomic,copy)NSString *directory,*binding;
@property(nonatomic,strong)NSData *key;
@property(nonatomic,strong)NSDictionary *highest,*active,*ready,*lease,*desired,*config;
@property(nonatomic)BOOL valid,loading;
@property(nonatomic)NSUInteger failureCount;
@property(nonatomic)NSTimeInterval nextFetch;
@property(nonatomic,strong)NSURLSession *session;
-(instancetype)initWithDirectory:(NSString *)directory binding:(NSString *)binding key:(NSData *)key;
-(BOOL)save;
-(void)cleanup;
-(NSString *)object:(NSDictionary *)descriptor;
-(BOOL)objectsValid:(NSDictionary *)manifest;
-(BOOL)acceptFresh:(NSDictionary *)manifest;
-(BOOL)commitIfSafe;
-(void)boundary:(BOOL)begin activating:(BOOL)activate;
-(NSURL *)source:(NSString *)slot;
-(void)fetchNext;
@end
@interface KRAReceiver:NSObject<NSURLSessionDataDelegate>
@property(nonatomic,weak)KRAStore *owner;
@property(nonatomic,strong)NSDictionary *descriptor;
@property(nonatomic,copy)NSString *slot;
@property(nonatomic,strong)NSMutableData *bytes;
@property(nonatomic)BOOL headersOkay;
@end
static KRAStore *KRAStoreShared;
@implementation KRAStore
-(instancetype)initWithDirectory:(NSString *)directory binding:(NSString *)binding key:(NSData *)key{
 if(!(self=[super init]))return nil;self.lock=NSRecursiveLock.new;self.directory=directory;self.binding=binding;self.key=key;self.highest=self.active=KRABundled();self.valid=key.length==32&&KRAHex(binding)&&KRADirectory(directory)&&KRADirectory([directory stringByAppendingPathComponent:@"objects"]);
 if(!self.valid)return self;NSString *path=[directory stringByAppendingPathComponent:@"state.json"];struct stat st;if(lstat(path.fileSystemRepresentation,&st)!=0){if(errno!=ENOENT)self.valid=NO;return self;}
 self.valid=NO;NSDictionary *env=KDGRead(path,65536);if(![env isKindOfClass:NSDictionary.class]||env.count!=2||![env[@"payload"]isKindOfClass:NSString.class]||![env[@"mac"]isKindOfClass:NSString.class])return self;
 NSData *raw=[[NSData alloc]initWithBase64EncodedString:env[@"payload"]options:0],*mac=[[NSData alloc]initWithBase64EncodedString:env[@"mac"]options:0];if(!raw||!KRAEqual(KRAMac(key,raw),mac))return self;
 NSDictionary *v=[NSJSONSerialization JSONObjectWithData:raw options:0 error:nil];if(![v isKindOfClass:NSDictionary.class]||v.count!=6||![v[@"schema"]isEqual:@1]||![v[@"binding"]isEqual:binding]||!KRAManifest(v[@"highest"])||!KRAManifest(v[@"active"])||!(v[@"ready"]==NSNull.null||KRAManifest(v[@"ready"]))||!(v[@"lease"]==NSNull.null||KRAManifest(v[@"lease"])))return self;
 for(NSString *name in @[@"active",@"ready",@"lease"])if(v[name]!=NSNull.null&&[v[name][@"generation"]longLongValue]>[v[@"highest"][@"generation"]longLongValue])return self;
 self.highest=v[@"highest"];self.active=v[@"active"];self.ready=v[@"ready"]==NSNull.null?nil:v[@"ready"];self.lease=v[@"lease"]==NSNull.null?nil:v[@"lease"];self.valid=YES;return self;
}
-(BOOL)save{
 if(!self.valid||self.key.length!=32)return NO;NSDictionary *record=@{@"schema":@1,@"binding":self.binding,@"highest":self.highest,@"active":self.active,@"ready":self.ready?:NSNull.null,@"lease":self.lease?:NSNull.null};
 NSData *raw=[NSJSONSerialization dataWithJSONObject:record options:NSJSONWritingSortedKeys error:nil];NSData *env=raw?[NSJSONSerialization dataWithJSONObject:@{@"payload":[raw base64EncodedStringWithOptions:0],@"mac":[KRAMac(self.key,raw)base64EncodedStringWithOptions:0]}options:0 error:nil]:nil;return KRAWrite([self.directory stringByAppendingPathComponent:@"state.json"],env);
}
-(NSString *)object:(NSDictionary *)d{
 if(!KRAHex(d[@"sha256"])||!KRADirectory([self.directory stringByAppendingPathComponent:@"objects"]))return nil;NSString *p=[[self.directory stringByAppendingPathComponent:@"objects"]stringByAppendingPathComponent:d[@"sha256"]];struct stat s;if(lstat(p.fileSystemRepresentation,&s)||!S_ISREG(s.st_mode)||s.st_size!=[d[@"size"]longLongValue]||s.st_size>KRAMax)return nil;NSData *bytes=[NSData dataWithContentsOfFile:p options:NSDataReadingMappedIfSafe error:nil];return bytes&&[KDGHash(bytes)isEqual:d[@"sha256"]]?p:nil;
}
-(BOOL)objectsValid:(NSDictionary *)m{if(!KRAManifest(m))return NO;for(NSDictionary *d in [m[@"assets"]allValues])if(![self object:d])return NO;return YES;}
-(BOOL)acceptFresh:(NSDictionary *)manifest{
 if(!KRAManifest(manifest)||self.key.length!=32)return NO;[self.lock lock];BOOL okay=NO;
 // This entry is called only after KU verifies a fresh server nonce/signature.
 if(!self.valid){self.highest=self.active=KRABundled();self.ready=self.lease=nil;self.valid=YES;}
 long long generation=[manifest[@"generation"]longLongValue],prior=[self.highest[@"generation"]longLongValue];
 if(generation>prior||(generation==prior&&[manifest isEqual:self.highest])){BOOL changed=generation>prior;self.highest=manifest.copy;self.desired=manifest.copy;if(changed){self.failureCount=0;self.nextFetch=0;}okay=[self save];}
 [self.lock unlock];if(okay){KDGEvent(@"asset.policy",@"info",@{@"generation":@(generation)});[self fetchNext];}return okay;
}
-(BOOL)commitIfSafe{
 [self.lock lock];BOOL safe=self.valid&&[KDGActivationState()isEqual:@"inactive"];
 if(!safe||!self.ready){[self.lock unlock];return NO;}
 if(![self objectsValid:self.ready]){KDGEvent(@"asset.fallback",@"warning",@{@"cause_code":@"ASSET_CACHE_INVALID"});[self.lock unlock];return NO;}
 NSDictionary *previous=self.active,*oldLease=self.lease;self.active=self.ready;self.ready=nil;self.lease=nil;BOOL okay=[self save];if(!okay){self.ready=self.active;self.active=previous;self.lease=oldLease;}
 else{KDGEvent(@"asset.commit",@"info",@{@"generation":self.active[@"generation"]});[self cleanup];}
 [self.lock unlock];return okay;
}
-(void)cleanup{
 NSMutableSet *keep=NSMutableSet.new;for(NSDictionary *m in @[self.active?:KRABundled(),self.highest?:KRABundled(),self.ready?:KRABundled(),self.lease?:KRABundled()])for(NSDictionary *d in[m[@"assets"]allValues])[keep addObject:d[@"sha256"]];
 NSString *folder=[self.directory stringByAppendingPathComponent:@"objects"];for(NSString *name in[NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:nil])if(KRAHex(name)&&![keep containsObject:name]){NSString *p=[folder stringByAppendingPathComponent:name];struct stat st;if(lstat(p.fileSystemRepresentation,&st)==0&&S_ISREG(st.st_mode))unlink(p.fileSystemRepresentation);}
}
-(void)boundary:(BOOL)begin activating:(BOOL)activate{
 [self.lock lock];if(begin&&activate&&[KDGActivationState()isEqual:@"inactive"]){[self commitIfSafe];self.lease=[self objectsValid:self.active]?self.active:KRABundled();if(![self.lease isEqual:self.active])KDGEvent(@"asset.fallback",@"warning",@{@"cause_code":@"ASSET_CACHE_INVALID",@"generation":self.active[@"generation"]});if(![self save])self.lease=KRABundled();}
 if(!begin&&!activate&&[KDGActivationState()isEqual:@"inactive"]){self.lease=nil;[self save];[self commitIfSafe];}[self.lock unlock];
}
-(NSURL *)source:(NSString *)slot{
 if(![KRASlots()containsObject:slot])return nil;[self.lock lock];NSDictionary *m=self.lease?:self.active,*descriptor=m[@"assets"][slot];NSString *p=self.valid&&descriptor?[self object:descriptor]:nil;
 if(descriptor&&!p)KDGEvent(@"asset.fallback",@"warning",@{@"asset_slot":slot,@"cause_code":@"ASSET_CACHE_INVALID",@"generation":m[@"generation"]});
 KDGEvent(@"asset.source",@"info",@{@"asset_slot":slot,@"source":p?@"cache":@"native",@"asset_generation":p?m[@"generation"]:@0});// An override lost during an operation must fail that operation, not mix
 // a different bundled resource into an already pinned generation.
 NSURL *result=p?[NSURL fileURLWithPath:p]:descriptor?[NSURL fileURLWithPath:[self.directory stringByAppendingPathComponent:@"invalid-resource-not-present"]]:nil;[self.lock unlock];return result;
}
-(void)fetchNext{
 [self.lock lock];if(!self.valid||self.loading||!self.desired||!self.config||NSProcessInfo.processInfo.systemUptime<self.nextFetch){[self.lock unlock];return;}
 NSDictionary *m=self.desired;NSString *slot=nil;NSDictionary *descriptor=nil;for(NSString *name in KRASlots()){NSDictionary *d=m[@"assets"][name];if(d&&![self object:d]){slot=name;descriptor=d;break;}}
 if(!slot){self.ready=m;self.desired=nil;if(![self save]){self.desired=m;self.ready=nil;}else [self commitIfSafe];[self.lock unlock];return;}
 NSDictionary *capacity=[NSFileManager.defaultManager attributesOfFileSystemForPath:self.directory error:nil];if([capacity[NSFileSystemFreeSize]unsignedLongLongValue]<[descriptor[@"size"]unsignedLongLongValue]+16*1024*1024){KDGEvent(@"asset.fallback",@"warning",@{@"cause_code":@"ASSET_STORAGE_UNAVAILABLE",@"asset_slot":slot});[self.lock unlock];return;}
 [self cleanup];self.loading=YES;KRAReceiver *receiver=KRAReceiver.new;receiver.owner=self;receiver.slot=slot;receiver.descriptor=descriptor;receiver.bytes=NSMutableData.new;
 NSURLSessionConfiguration *configuration=NSURLSessionConfiguration.ephemeralSessionConfiguration;configuration.URLCache=nil;configuration.HTTPCookieStorage=nil;configuration.URLCredentialStorage=nil;configuration.timeoutIntervalForRequest=20;configuration.timeoutIntervalForResource=30;
 self.session=[NSURLSession sessionWithConfiguration:configuration delegate:receiver delegateQueue:nil];NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://kernal-app-updates.breiner14ramirez.workers.dev/v1/assets/download"]];request.HTTPMethod=@"POST";request.HTTPBody=[NSJSONSerialization dataWithJSONObject:@{@"client":self.config[@"client"],@"sha256":descriptor[@"sha256"]}options:0 error:nil];[request setValue:@"application/json"forHTTPHeaderField:@"Content-Type"];[request setValue:[@"Bearer "stringByAppendingString:self.config[@"credential"]]forHTTPHeaderField:@"Authorization"];
 KDGEvent(@"asset.download",@"info",@{@"asset_slot":slot,@"phase":@"start",@"generation":m[@"generation"]});[[self.session dataTaskWithRequest:request]resume];[self.lock unlock];
}
@end
@implementation KRAReceiver
-(void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void(^)(NSURLRequest *))handler{handler(nil);}
-(void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveResponse:(NSURLResponse *)response completionHandler:(void(^)(NSURLSessionResponseDisposition))handler{
 NSHTTPURLResponse *http=[response isKindOfClass:NSHTTPURLResponse.class]?(id)response:nil;self.headersOkay=http.statusCode==200&&response.expectedContentLength==[self.descriptor[@"size"]longLongValue]&&[http.MIMEType isEqual:@"application/octet-stream"];
 handler(self.headersOkay?NSURLSessionResponseAllow:NSURLSessionResponseCancel);
}
-(void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data{if(self.bytes.length+data.length>[self.descriptor[@"size"]unsignedIntegerValue]){[task cancel];return;}[self.bytes appendData:data];}
-(void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didFinishCollectingMetrics:(NSURLSessionTaskMetrics *)metrics{KDGRecordMetrics(task,metrics,@"basic");}
-(void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error{
 KRAStore *store=self.owner;if(!store){[session finishTasksAndInvalidate];return;}[store.lock lock];BOOL okay=!error&&self.headersOkay&&self.bytes.length==[self.descriptor[@"size"]unsignedIntegerValue]&&[KDGHash(self.bytes)isEqual:self.descriptor[@"sha256"]]&&self.bytes.length>=64&&memcmp(self.bytes.bytes,"UnityFS\0",8)==0;
 if(okay)okay=KRAWrite([[store.directory stringByAppendingPathComponent:@"objects"]stringByAppendingPathComponent:self.descriptor[@"sha256"]],self.bytes);store.loading=NO;store.session=nil;NSUInteger delay=0;if(okay){store.failureCount=0;store.nextFetch=0;}else{store.failureCount=MIN(5,store.failureCount+1);NSUInteger delays[]={15,60,300,900,3600};delay=delays[store.failureCount-1];store.nextFetch=NSProcessInfo.processInfo.systemUptime+delay;}
 NSMutableDictionary *a=[@{@"asset_slot":self.slot,@"outcome":okay?@"ok":@"failed",@"bytes":@(self.bytes.length),@"asset_sha256":self.descriptor[@"sha256"]}mutableCopy];if(error)[a addEntriesFromDictionary:KDGErrorAttrs(error)];if(!okay&&!a[@"cause_code"])a[@"cause_code"]=@"ASSET_DOWNLOAD_FAILED";KDGEvent(@"asset.validate",okay?@"info":@"warning",a);
 [store.lock unlock];[session finishTasksAndInvalidate];if(okay)[store fetchNext];else dispatch_after(dispatch_time(DISPATCH_TIME_NOW,delay*NSEC_PER_SEC),dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{[store fetchNext];});
}
@end
static void KRAConfigure(NSDictionary *config){
 if(![config isKindOfClass:NSDictionary.class]||!KRAHex(config[@"recipientBinding"]))return;
 @synchronized(KRAStore.class){if(KRAStoreShared){if([KRAStoreShared.binding isEqual:config[@"recipientBinding"]])KRAStoreShared.config=config;return;}
 NSString *root=[NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,NSUserDomainMask,YES).firstObject stringByAppendingPathComponent:@"KERNAL/RemoteAssets-v1"];KRAStoreShared=[[KRAStore alloc]initWithDirectory:root binding:config[@"recipientBinding"]key:KRAKey(config[@"recipientBinding"])];KRAStoreShared.config=config;}
}
static void KRAAcceptTrustedPolicy(NSDictionary *policy){NSDictionary *m=policy[@"remote_assets"];if(!KRAManifest(m))return;dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{[KRAStoreShared acceptFresh:m];});}
__attribute__((visibility("default"))) void KernalRemoteAssetBoundary(BOOL begin,BOOL activating){[KRAStoreShared boundary:begin activating:activating];}
__attribute__((visibility("default"))) NSInteger KernalRemoteAssetGeneration(void){KRAStore *s=KRAStoreShared;[s.lock lock];NSInteger n=[(s.lease?:s.active)[@"generation"]integerValue];[s.lock unlock];return n;}
static id(*KRACacheOriginal)(id,SEL,id);static id(*KRAShaderOriginal)(id,SEL,NSInteger);
static NSString *KRAZone(id zone){if(![zone isKindOfClass:NSString.class])return nil;return @{@"cabeza":@"head",@"cuello":@"neck",@"pecho":@"chest",@"head":@"head",@"neck":@"neck",@"chest":@"chest"}[zone];}
static id KRACacheURL(id self,SEL sel,id zone){NSString *slot=KRAZone(zone);NSURL *url=slot?[KRAStoreShared source:slot]:nil;return url?:KRACacheOriginal(self,sel,zone);}
static id KRAShaderURL(id self,SEL sel,NSInteger index){NSString *slot=index==1||(index>=3&&index<=7)?[NSString stringWithFormat:@"weapon_%ld",(long)index]:nil;NSURL *url=slot?[KRAStoreShared source:slot]:nil;return url?:KRAShaderOriginal(self,sel,index);}
static void KRAInstall(void){
 static BOOL installed=NO;if(installed)return;Class cls=NSClassFromString(@"AssetManager");Method cache=class_getInstanceMethod(cls,NSSelectorFromString(@"cacheResReplacementURLForZone:")),shader=class_getInstanceMethod(cls,NSSelectorFromString(@"shaderReplacementURLForOption:"));if(!cache||!shader||method_getNumberOfArguments(cache)!=3||method_getNumberOfArguments(shader)!=3)return;
 char t[16]={0};method_getReturnType(cache,t,sizeof(t));if(strcmp(t,"@"))return;method_getReturnType(shader,t,sizeof(t));if(strcmp(t,"@"))return;method_getArgumentType(cache,2,t,sizeof(t));if(strcmp(t,"@"))return;method_getArgumentType(shader,2,t,sizeof(t));if(strcmp(t,@encode(NSInteger)))return;
 KRACacheOriginal=(void *)method_setImplementation(cache,(IMP)KRACacheURL);KRAShaderOriginal=(void *)method_setImplementation(shader,(IMP)KRAShaderURL);installed=YES;
}
