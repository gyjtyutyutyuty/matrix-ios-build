// Runtime destinations only. Bundled replacements, backups and file operations
// remain owned by the existing AssetManager. A config receipt never writes a game file.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import <CommonCrypto/CommonHMAC.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <sys/stat.h>
#import <fcntl.h>
#import <unistd.h>
#import <TargetConditionals.h>

static NSString * const KGRWeapon=@"Documents/contentcache/Optional/ios/gameassetbundles/shaders.P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D";
static NSString * const KGRNeck=@"Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/assetindexer.U6Zffc4YIR3DslNj3cXvYGAqz58~3D";
static BOOL KGRPath(NSString *value,BOOL weapon){
    if(![value isKindOfClass:NSString.class]||value.length>240)return NO;
    NSString *prefix=weapon?@"Documents/contentcache/Optional/ios/gameassetbundles/shaders.":@"Documents/contentcache/Compulsory/ios/gameassetbundles/avatar/assetindexer.";
    if(![value hasPrefix:prefix])return NO;
    NSString *name=[value substringFromIndex:prefix.length];
    return name.length>0&&name.length<=160&&[name rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_~=-"]invertedSet]].location==NSNotFound;
}
static BOOL KGRVersion(id value){return [value isKindOfClass:NSNumber.class]&&CFGetTypeID((__bridge CFTypeRef)value)!=CFBooleanGetTypeID()&&[value doubleValue]==[value integerValue]&&[value integerValue]>=0&&[value integerValue]<=1000000000;}
static BOOL KGRConfig(id value){return [value isKindOfClass:NSDictionary.class]&&[value count]==4&&KGRVersion(value[@"version"])&&([value[@"updated_at"]isKindOfClass:NSNumber.class]&&CFGetTypeID((__bridge CFTypeRef)value[@"updated_at"])!=CFBooleanGetTypeID()&&[value[@"updated_at"]doubleValue]==[value[@"updated_at"]longLongValue]&&[value[@"updated_at"]longLongValue]>=0&&[value[@"updated_at"]longLongValue]<=7258118400LL)&&KGRPath(value[@"weapon_path"],YES)&&KGRPath(value[@"neck_path"],NO);}
static NSDictionary *KGRDefaults(void){return @{@"version":@0,@"weapon_path":KGRWeapon,@"neck_path":KGRNeck,@"updated_at":@0};}
static NSString *KGRName(NSString *key){return [key isEqual:@"shaders"]?@"weapon_path":[key isEqual:@"cache_res"]?@"neck_path":nil;}
static NSData *KGRStateKey(BOOL create){
    NSMutableDictionary *query=[@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,(__bridge id)kSecAttrService:@"com.kernal.ios.routes-state",(__bridge id)kSecAttrAccount:@"v1",(__bridge id)kSecReturnData:@YES}mutableCopy];
    CFTypeRef raw=NULL;OSStatus status=SecItemCopyMatching((__bridge CFDictionaryRef)query,&raw);
    if(status==errSecSuccess){NSData *data=CFBridgingRelease(raw);return data.length==32?data:nil;}
    if(status!=errSecItemNotFound||!create)return nil;
    NSMutableData *key=[NSMutableData dataWithLength:32];if(SecRandomCopyBytes(kSecRandomDefault,key.length,key.mutableBytes)!=errSecSuccess)return nil;
    [query removeObjectForKey:(__bridge id)kSecReturnData];query[(__bridge id)kSecValueData]=key;query[(__bridge id)kSecAttrAccessible]=(__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
    return SecItemAdd((__bridge CFDictionaryRef)query,NULL)==errSecSuccess?key:nil;
}
static NSData *KGRMac(NSData *key,NSData *data){unsigned char out[CC_SHA256_DIGEST_LENGTH];CCHmac(kCCHmacAlgSHA256,key.bytes,key.length,data.bytes,data.length,out);return [NSData dataWithBytes:out length:sizeof(out)];}
static BOOL KGREqual(NSData *a,NSData *b){if(a.length!=32||b.length!=32)return NO;const unsigned char *x=a.bytes,*y=b.bytes;unsigned char diff=0;for(int i=0;i<32;i++)diff|=x[i]^y[i];return diff==0;}

@interface KGRStore:NSObject
@property(nonatomic,strong)NSRecursiveLock *lock;
@property(nonatomic,copy)NSString *path;
@property(nonatomic,strong)NSData *key;
@property(nonatomic,strong)NSDictionary *desired;
@property(nonatomic,strong)NSMutableDictionary *pins;
@property(nonatomic,strong)NSMutableSet *restoredKeys;
@property(nonatomic)BOOL valid;
-(instancetype)initWithPath:(NSString *)path key:(NSData *)key;
-(BOOL)save;
-(BOOL)accept:(NSDictionary *)config;
-(NSString *)route:(NSString *)key;
-(BOOL)pin;
-(BOOL)restored:(NSString *)key;
@end
@implementation KGRStore
-(instancetype)initWithPath:(NSString *)path key:(NSData *)key{
    if(!(self=[super init]))return nil;self.lock=NSRecursiveLock.new;self.path=path;self.key=key;self.desired=KGRDefaults();
    // Migration is conservative: existing modifications retain their original
    // destinations until a successful normal Apagar restores each file.
    self.pins=[@{@"shaders":KGRWeapon,@"cache_res":KGRNeck}mutableCopy];self.restoredKeys=NSMutableSet.new;self.valid=key.length==32;
    struct stat st;if(lstat(path.fileSystemRepresentation,&st)!=0){if(errno!=ENOENT)self.valid=NO;return self;}
    self.valid=NO;if(!S_ISREG(st.st_mode)||st.st_size<=0||st.st_size>16384||key.length!=32)return self;
    NSData *bytes=[NSData dataWithContentsOfFile:path];NSDictionary *envelope=bytes?[NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil]:nil;
    if(![envelope isKindOfClass:NSDictionary.class]||envelope.count!=2)return self;
    if(![envelope[@"payload"]isKindOfClass:NSString.class]||![envelope[@"mac"]isKindOfClass:NSString.class])return self;
    NSData *data=[[NSData alloc]initWithBase64EncodedString:envelope[@"payload"]?:@""options:0],*mac=[[NSData alloc]initWithBase64EncodedString:envelope[@"mac"]?:@""options:0];
    if(!data||!KGREqual(KGRMac(key,data),mac))return self;
    NSDictionary *record=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if(![record isKindOfClass:NSDictionary.class]||record.count!=4||![record[@"schema"]isEqual:@1]||!KGRConfig(record[@"desired"])||![record[@"pins"]isKindOfClass:NSDictionary.class]||!([record[@"pins"]count]==0||[record[@"pins"]count]==2)||![record[@"restored"]isKindOfClass:NSArray.class]||[record[@"restored"]count]>1)return self;
    for(NSString *name in record[@"pins"]){NSString *field=KGRName(name);if(!field||!KGRPath(record[@"pins"][name],[name isEqual:@"shaders"]))return self;}
    for(id name in record[@"restored"])if(!KGRName(name)||!record[@"pins"][name])return self;
    self.desired=record[@"desired"];self.pins=[record[@"pins"]mutableCopy];self.restoredKeys=[NSMutableSet setWithArray:record[@"restored"]];self.valid=YES;return self;
}
-(BOOL)save{
    if(!self.valid)return NO;
    NSString *folder=self.path.stringByDeletingLastPathComponent;struct stat st;
    if(![NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:nil]||lstat(folder.fileSystemRepresentation,&st)||!S_ISDIR(st.st_mode)){self.valid=NO;return NO;}
    NSData *body=[NSJSONSerialization dataWithJSONObject:@{@"schema":@1,@"desired":self.desired,@"pins":self.pins,@"restored":self.restoredKeys.allObjects}options:NSJSONWritingSortedKeys error:nil];
    NSData *bytes=body?[NSJSONSerialization dataWithJSONObject:@{@"payload":[body base64EncodedStringWithOptions:0],@"mac":[KGRMac(self.key,body)base64EncodedStringWithOptions:0]}options:0 error:nil]:nil;
    NSString *temporary=[folder stringByAppendingPathComponent:[@".routes-"stringByAppendingString:NSUUID.UUID.UUIDString]];int fd=bytes?open(temporary.fileSystemRepresentation,O_CREAT|O_EXCL|O_WRONLY|O_NOFOLLOW,0600):-1;
    if(fd<0){self.valid=NO;return NO;}NSUInteger done=0;BOOL okay=YES;
    while(done<bytes.length){ssize_t n=write(fd,(const char *)bytes.bytes+done,bytes.length-done);if(n<0&&errno==EINTR)continue;if(n<=0){okay=NO;break;}done+=(NSUInteger)n;}
    if(okay&&fsync(fd))okay=NO;if(close(fd))okay=NO;
#if TARGET_OS_IPHONE
    if(okay)okay=[NSFileManager.defaultManager setAttributes:@{NSFileProtectionKey:NSFileProtectionComplete}ofItemAtPath:temporary error:nil];
#endif
    if(okay&&rename(temporary.fileSystemRepresentation,self.path.fileSystemRepresentation))okay=NO;
    if(!okay){unlink(temporary.fileSystemRepresentation);self.valid=NO;return NO;}
    NSURL *url=[NSURL fileURLWithPath:self.path];[url setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];return YES;
}
-(BOOL)accept:(NSDictionary *)config{
    if(!KGRConfig(config))return NO;[self.lock lock];BOOL okay=NO;
    if(self.valid&&[config[@"version"]integerValue]>[self.desired[@"version"]integerValue]){self.desired=config.copy;okay=[self save];}
    else if(self.valid&&[config isEqual:self.desired])okay=YES;
    [self.lock unlock];return okay;
}
-(NSString *)route:(NSString *)key{[self.lock lock];NSString *field=KGRName(key);NSString *route=self.valid&&field?(self.pins[key]?:self.desired[field]):nil;[self.lock unlock];return route;}
-(BOOL)pin{
    if(!self.valid)return NO;
    for(NSString *key in @[@"shaders",@"cache_res"])if(!self.pins[key])self.pins[key]=self.desired[KGRName(key)];
    [self.restoredKeys removeAllObjects];
    return [self save];
}
-(BOOL)restored:(NSString *)key{
    if(!self.valid||!KGRName(key))return NO;
    if(!self.pins.count)return YES;
    [self.restoredKeys addObject:key];
    if(self.restoredKeys.count==2){[self.pins removeAllObjects];[self.restoredKeys removeAllObjects];}
    return [self save];
}
@end

static KGRStore *KGRShared;
static id(*KGROriginalFull)(id,SEL,id);
static id(*KGROriginalResolved)(id,SEL);
static BOOL(*KGROriginalReplace)(id,SEL,id,id,NSError **);
static BOOL(*KGROriginalRestore)(id,SEL,id,NSError **);
static BOOL(*KGROriginalShader)(id,SEL,NSInteger,NSError **);
static BOOL(*KGROriginalCache)(id,SEL,id,NSError **);
static NSString *KGRSafePath(NSString *original,NSString *route,BOOL weapon){
    NSString *base=weapon?KGRWeapon:KGRNeck;
    if(!KGRPath(route,weapon)||![original isKindOfClass:NSString.class]||![original hasSuffix:base]||![original hasPrefix:@"/"])return nil;
    NSString *root=[original substringToIndex:original.length-base.length];
    if(![root hasSuffix:@"/"])return nil;
    root=[[root stringByStandardizingPath]stringByResolvingSymlinksInPath];
    NSString *full=[root stringByAppendingPathComponent:route];struct stat st;NSString *current=root;
    NSArray *parts=route.pathComponents;
    for(NSUInteger i=0;i<parts.count;i++){
        current=[current stringByAppendingPathComponent:parts[i]];
        if(lstat(current.fileSystemRepresentation,&st)||S_ISLNK(st.st_mode)||(i+1==parts.count?!S_ISREG(st.st_mode):!S_ISDIR(st.st_mode)))return nil;
    }
    NSString *backup=[full stringByAppendingString:@".backup"];
    if(lstat(backup.fileSystemRepresentation,&st)==0){if(!S_ISREG(st.st_mode))return nil;}else if(errno!=ENOENT)return nil;
    return full;
}
static id KGRFull(id manager,SEL selector,id key){
    NSString *field=KGRName(key);id original=KGROriginalFull(manager,selector,key);if(!field)return original;
    // The old cache locator can be nil after a game update renames its file.
    // Use only the container returned by the existing authorized locator.
    NSString *base=[key isEqual:@"shaders"]?KGRWeapon:KGRNeck;
    if(![original isKindOfClass:NSString.class]||![original hasSuffix:base]){
        SEL lookup=NSSelectorFromString(@"freeFireDataContainer");
        id root=[manager respondsToSelector:lookup]?((id(*)(id,SEL))objc_msgSend)(manager,lookup):nil;
        original=[root isKindOfClass:NSString.class]&&[root hasPrefix:@"/"]?[root stringByAppendingPathComponent:base]:nil;
    }
    return KGRSafePath(original,[KGRShared route:key],[key isEqual:@"shaders"]);
}
static id KGRResolved(id manager,SEL selector){return KGRFull(manager,NSSelectorFromString(@"fullPathForFileKey:"),@"cache_res");}
static void KGRError(NSError **error){if(error)*error=[NSError errorWithDomain:@"KERNAL.Routes"code:52 userInfo:@{NSLocalizedDescriptionKey:@"No se pudo comprobar la ruta o su respaldo. No se cambiaron archivos."}];}
static BOOL KGRReplace(id manager,SEL selector,id key,id file,NSError **error){
    if([key isEqual:@"shaders"]&&!KWFAllowed())return KWFError(error);
    if(!KGRName(key))return KGROriginalReplace(manager,selector,key,file,error);
    [KGRShared.lock lock];BOOL okay=[KGRShared pin]&&KGRFull(manager,NSSelectorFromString(@"fullPathForFileKey:"),key)!=nil;
    if(okay)okay=KGROriginalReplace(manager,selector,key,file,error);else KGRError(error);
    [KGRShared.lock unlock];return okay;
}
static BOOL KGRRestore(id manager,SEL selector,id key,NSError **error){
    if(!KGRName(key))return KGROriginalRestore(manager,selector,key,error);
    [KGRShared.lock lock];BOOL okay=KGRFull(manager,NSSelectorFromString(@"fullPathForFileKey:"),key)!=nil;
    if(okay)okay=KGROriginalRestore(manager,selector,key,error);else KGRError(error);
    if([key isEqual:@"shaders"])KDGEvent(@"weapon.restore",okay?@"info":@"error",@{@"outcome":okay?@"ok":@"failed"});
    if(okay)okay=[KGRShared restored:key];[KGRShared.lock unlock];return okay;
}
static BOOL KGRShader(id manager,SEL selector,NSInteger option,NSError **error){
    if(!KWFAllowed())return KWFError(error);
    [KGRShared.lock lock];BOOL okay=[KGRShared pin]&&KGRFull(manager,NSSelectorFromString(@"fullPathForFileKey:"),@"shaders")!=nil;
    if(okay)okay=KGROriginalShader(manager,selector,option,error);else KGRError(error);
    [KGRShared.lock unlock];return okay;
}
static BOOL KGRCache(id manager,SEL selector,id zone,NSError **error){
    [KGRShared.lock lock];BOOL okay=[KGRShared pin]&&KGRFull(manager,NSSelectorFromString(@"fullPathForFileKey:"),@"cache_res")!=nil;
    if(okay)okay=KGROriginalCache(manager,selector,zone,error);else KGRError(error);
    [KGRShared.lock unlock];return okay;
}
static BOOL KGRMethod(Class cls,NSString *name,unsigned count,char type){Method method=class_getInstanceMethod(cls,NSSelectorFromString(name));if(!method||method_getNumberOfArguments(method)!=count)return NO;char *actual=method_copyReturnType(method);BOOL okay=actual&&(actual[0]==type||(type=='B'&&actual[0]=='c'));free(actual);return okay;}
static BOOL KGRInactive(NSString *support){
    NSString *path=[support stringByAppendingPathComponent:@"KERNAL/ActivationOrder-v1.plist"];struct stat st;
    if(lstat(path.fileSystemRepresentation,&st))return errno==ENOENT;
    if(!S_ISREG(st.st_mode)||st.st_size<=0||st.st_size>4096)return NO;
    NSDictionary *value=[NSDictionary dictionaryWithContentsOfFile:path];
    return [value[@"version"]isEqual:@1]&&[value[@"state"]isEqual:@"inactive"];
}
static void KGRInstall(void){
    @synchronized(KGRStore.class){
    static BOOL installed=NO;if(installed)return;
    Class cls=NSClassFromString(@"AssetManager");if(!KGRMethod(cls,@"fullPathForFileKey:",3,'@')||!KGRMethod(cls,@"resolvedCacheTargetPath",2,'@')||!KGRMethod(cls,@"replaceFileKey:withDownloadedFile:error:",5,'B')||!KGRMethod(cls,@"restoreOriginalForFileKey:error:",4,'B')||!KGRMethod(cls,@"replaceShaderForOption:error:",4,'B')||!KGRMethod(cls,@"replaceCacheResForZone:error:",4,'B'))return;
    NSString *support=NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,NSUserDomainMask,YES).firstObject;
    NSString *path=[support stringByAppendingPathComponent:@"KERNAL/Routes-v1.dat"];
    if(!KGRShared){
        BOOL first=![NSFileManager.defaultManager fileExistsAtPath:path];
        KGRShared=[[KGRStore alloc]initWithPath:path key:KGRStateKey(first)];
        if(first&&KGRShared.valid&&KGRInactive(support)){[KGRShared.pins removeAllObjects];[KGRShared save];}
    }
    KGROriginalFull=(void *)method_setImplementation(class_getInstanceMethod(cls,NSSelectorFromString(@"fullPathForFileKey:")),(IMP)KGRFull);
    KGROriginalResolved=(void *)method_setImplementation(class_getInstanceMethod(cls,NSSelectorFromString(@"resolvedCacheTargetPath")),(IMP)KGRResolved);
    KGROriginalReplace=(void *)method_setImplementation(class_getInstanceMethod(cls,NSSelectorFromString(@"replaceFileKey:withDownloadedFile:error:")),(IMP)KGRReplace);
    KGROriginalRestore=(void *)method_setImplementation(class_getInstanceMethod(cls,NSSelectorFromString(@"restoreOriginalForFileKey:error:")),(IMP)KGRRestore);
    KGROriginalShader=(void *)method_setImplementation(class_getInstanceMethod(cls,NSSelectorFromString(@"replaceShaderForOption:error:")),(IMP)KGRShader);
    KGROriginalCache=(void *)method_setImplementation(class_getInstanceMethod(cls,NSSelectorFromString(@"replaceCacheResForZone:error:")),(IMP)KGRCache);
    installed=YES;
    }
}
__attribute__((visibility("default"))) const char *KernalConfiguredAssetRelativePath(int kind){
    // The two independent thread-local buffers survive autorelease pools and
    // calling the resolver for the other destination in the same validation.
    static _Thread_local char buffers[2][241];if(kind!=0&&kind!=1)return NULL;
    KGRInstall();NSString *value=[KGRShared route:kind?@"shaders":@"cache_res"];
    if(!KGRPath(value,kind==1))return NULL;
    const char *bytes=value.UTF8String;size_t length=bytes?strlen(bytes):0;if(!length||length>240)return NULL;
    memcpy(buffers[kind],bytes,length+1);return buffers[kind];
}
static void KGRAcceptTrustedPolicy(NSDictionary *policy){
    KWFAcceptTrustedPolicy(policy);KDGAcceptTrustedPolicy(policy);
    NSDictionary *routes=policy[@"global_routes"];if(!KGRConfig(routes))return;
    KGRInstall();if(!KGRShared)return;dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{[KGRShared accept:routes];});
}
