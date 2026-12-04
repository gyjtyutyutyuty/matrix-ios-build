// Bounded device-local lease after the existing LIVE Keygen validation.
// This file adds no provider token, network endpoint, offline renewal or grace.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import <CommonCrypto/CommonCrypto.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <mach/mach_time.h>
#import <sys/sysctl.h>
#import <math.h>
#import <dispatch/dispatch.h>

static const NSTimeInterval KLSMaxAge=1800.0;
static IMP KLSOriginalLogin,KLSOriginalRestore,KLSOriginalClear;
static NSString *(*KLSRememberedKey)(void);
static NSObject *KLSGuard;
static NSMutableDictionary *KLSPending;
static NSUInteger KLSEpoch;
static NSString *KLSCurrentBinding;

#ifdef KERNAL_LEASE_TEST
static NSMutableDictionary *KLSTestStore;
static NSTimeInterval KLSTestWall,KLSTestMono;
static NSString *KLSTestBoot,*KLSTestFingerprint,*KLSTestBundle;
static BOOL KLSTestWriteFails;
#endif

static NSObject *KLSLock(void) {
    static dispatch_once_t once;
    dispatch_once(&once,^{KLSGuard=[NSObject new];KLSPending=[NSMutableDictionary new];});
    return KLSGuard;
}
static NSTimeInterval KLSWall(void) {
#ifdef KERNAL_LEASE_TEST
    return KLSTestWall;
#else
    return NSDate.date.timeIntervalSince1970;
#endif
}
static NSTimeInterval KLSMono(void) {
#ifdef KERNAL_LEASE_TEST
    return KLSTestMono;
#else
    mach_timebase_info_data_t info={0};
    if(mach_timebase_info(&info)!=KERN_SUCCESS||!info.denom)return NAN;
    return (double)mach_continuous_time()*(double)info.numer/(double)info.denom/1e9;
#endif
}
static NSString *KLSBoot(void) {
#ifdef KERNAL_LEASE_TEST
    return KLSTestBoot;
#else
    char value[128]={0};size_t length=sizeof(value);
    if(sysctlbyname("kern.bootsessionuuid",value,&length,NULL,0)||length<2||length>sizeof(value))return nil;
    value[sizeof(value)-1]=0;NSString *s=[[NSString alloc]initWithUTF8String:value];
    return [[NSUUID alloc]initWithUUIDString:s]?s:nil;
#endif
}
static NSString *KLSBundle(void) {
#ifdef KERNAL_LEASE_TEST
    return KLSTestBundle;
#else
    return NSBundle.mainBundle.bundleIdentifier;
#endif
}
static NSDictionary *KLSQuery(NSString *account) {
    NSString *bundle=KLSBundle();if(!bundle.length||bundle.length>255)return nil;
    return @{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
      (__bridge id)kSecAttrService:[@"com.kernal.ios.lease.v1." stringByAppendingString:bundle],
      (__bridge id)kSecAttrAccount:account,(__bridge id)kSecAttrSynchronizable:@NO};
}
static NSData *KLSRead(NSString *account) {
#ifdef KERNAL_LEASE_TEST
    return KLSTestStore[account];
#else
    NSDictionary *base=KLSQuery(account);if(!base)return nil;
    NSMutableDictionary *q=base.mutableCopy;q[(__bridge id)kSecReturnData]=@YES;q[(__bridge id)kSecMatchLimit]=(__bridge id)kSecMatchLimitOne;
    CFTypeRef object=NULL;OSStatus status=SecItemCopyMatching((__bridge CFDictionaryRef)q,&object);
    id value=CFBridgingRelease(object);
    return status==errSecSuccess&&[value isKindOfClass:NSData.class]&&[value length]<=16384?value:nil;
#endif
}
static BOOL KLSWrite(NSString *account,NSData *data) {
    if(![data isKindOfClass:NSData.class]||data.length>16384)return NO;
#ifdef KERNAL_LEASE_TEST
    if(KLSTestWriteFails)return NO;KLSTestStore[account]=data;return YES;
#else
    NSDictionary *q=KLSQuery(account);if(!q)return NO;
    NSDictionary *attrs=@{(__bridge id)kSecValueData:data,(__bridge id)kSecAttrAccessible:(__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly};
    OSStatus status=SecItemUpdate((__bridge CFDictionaryRef)q,(__bridge CFDictionaryRef)attrs);
    if(status==errSecItemNotFound){NSMutableDictionary *all=q.mutableCopy;[all addEntriesFromDictionary:attrs];status=SecItemAdd((__bridge CFDictionaryRef)all,NULL);}
    return status==errSecSuccess;
#endif
}
static void KLSDeleteRecord(void) {
#ifdef KERNAL_LEASE_TEST
    [KLSTestStore removeObjectForKey:@"record"];
#else
    NSDictionary *q=KLSQuery(@"record");if(q)SecItemDelete((__bridge CFDictionaryRef)q);
#endif
}
static NSString *KLSFingerprint(void) {
#ifdef KERNAL_LEASE_TEST
    return KLSTestFingerprint;
#else
    NSDictionary *q=@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService:@"com.kernal.ios.license",(__bridge id)kSecAttrAccount:@"KERNAL_DEVICE_ID",
        (__bridge id)kSecReturnData:@YES,(__bridge id)kSecMatchLimit:(__bridge id)kSecMatchLimitOne};
    CFTypeRef object=NULL;OSStatus status=SecItemCopyMatching((__bridge CFDictionaryRef)q,&object);id data=CFBridgingRelease(object);
    if(status!=errSecSuccess||![data isKindOfClass:NSData.class]||[data length]>256)return nil;
    NSString *value=[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding];
    return [[NSUUID alloc]initWithUUIDString:value]?value:nil;
#endif
}
static NSString *KLSBinding(NSString *key,NSString *fingerprint) {
    if(![key isKindOfClass:NSString.class]||!key.length||key.length>256||!fingerprint.length||!KLSBundle().length)return nil;
    NSData *data=[NSJSONSerialization dataWithJSONObject:@[key,fingerprint,KLSBundle()] options:0 error:nil];
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];CC_SHA256(data.bytes,(CC_LONG)data.length,hash);
    NSMutableString *s=[NSMutableString new];for(NSUInteger i=0;i<sizeof(hash);i++)[s appendFormat:@"%02x",hash[i]];return s;
}
static NSData *KLSSecret(BOOL create) {
    NSData *secret=KLSRead(@"seal");if(secret.length==32)return secret;
    if(!create)return nil;
    unsigned char bytes[32];if(SecRandomCopyBytes(kSecRandomDefault,sizeof(bytes),bytes)!=errSecSuccess)return nil;
    secret=[NSData dataWithBytes:bytes length:sizeof(bytes)];memset(bytes,0,sizeof(bytes));
    return KLSWrite(@"seal",secret)?secret:nil;
}
static NSData *KLSMac(NSData *secret,NSData *payload) {
    unsigned char mac[CC_SHA256_DIGEST_LENGTH];CCHmac(kCCHmacAlgSHA256,secret.bytes,secret.length,payload.bytes,payload.length,mac);
    return [NSData dataWithBytes:mac length:sizeof(mac)];
}
static BOOL KLSEqual(NSData *a,NSData *b) {
    if(a.length!=32||b.length!=32)return NO;const unsigned char *x=a.bytes,*y=b.bytes;unsigned char diff=0;
    for(NSUInteger i=0;i<32;i++)diff|=x[i]^y[i];return diff==0;
}
static NSTimeInterval KLSDate(id text) {
    if(![text isKindOfClass:NSString.class]||[text length]>80)return NAN;
    NSISO8601DateFormatter *f=[NSISO8601DateFormatter new];NSDate *d=[f dateFromString:text];
    if(!d){f.formatOptions=NSISO8601DateFormatWithInternetDateTime|NSISO8601DateFormatWithFractionalSeconds;d=[f dateFromString:text];}
    return d?d.timeIntervalSince1970:NAN;
}
static BOOL KLSBool(id value,BOOL expected) {
    return [value isKindOfClass:NSNumber.class]&&CFGetTypeID((__bridge CFTypeRef)value)==CFBooleanGetTypeID()&&[value boolValue]==expected;
}
static NSDictionary *KLSResponse(id value) {
    if(![value isKindOfClass:NSDictionary.class])return nil;
    NSDictionary *meta=value[@"meta"],*data=value[@"data"];
    if(![meta isKindOfClass:NSDictionary.class]||![data isKindOfClass:NSDictionary.class]||!KLSBool(meta[@"valid"],YES))return nil;
    NSDictionary *a=data[@"attributes"],*relationships=data[@"relationships"];
    if(![a isKindOfClass:NSDictionary.class]||![relationships isKindOfClass:NSDictionary.class]||!KLSBool(a[@"suspended"],NO))return nil;
    if(![@[@"ACTIVE",@"EXPIRING"] containsObject:a[@"status"]]||![data[@"id"] isKindOfClass:NSString.class])return nil;
    double ts=KLSDate(meta[@"ts"]),expiry=KLSDate(a[@"expiry"]);
    if(!isfinite(ts)||!isfinite(expiry)||expiry<=ts)return nil;
    // Persist only the response fields needed for an accepted login. No key,
    // account owner, user, metadata, email, bearer token or request body.
    NSMutableDictionary *rels=[NSMutableDictionary new];
    for(NSString *name in @[@"product",@"policy"]){
        id rel=relationships[name];id item=[rel isKindOfClass:NSDictionary.class]?rel[@"data"]:nil;
        if(![item isKindOfClass:NSDictionary.class]||![item[@"id"] isKindOfClass:NSString.class])return nil;
        rels[name]=@{@"data":@{@"id":item[@"id"]}};
    }
    return @{@"meta":@{@"valid":@YES,@"code":@"VALID",@"ts":meta[@"ts"]},
        @"data":@{@"id":data[@"id"],@"type":@"licenses",@"attributes":@{@"status":a[@"status"],@"suspended":@NO,@"expiry":a[@"expiry"]},@"relationships":rels}};
}
static BOOL KLSFiniteNumber(id value) {
    return [value isKindOfClass:NSNumber.class]&&CFGetTypeID((__bridge CFTypeRef)value)!=CFBooleanGetTypeID()&&isfinite([value doubleValue]);
}
static NSDictionary *KLSLoadValidated(NSString *key) {
    NSString *binding=KLSBinding(key,KLSFingerprint()),*boot=KLSBoot();if(!binding||!boot)return nil;
    NSData *secret=KLSSecret(NO),*data=KLSRead(@"record");if(secret.length!=32||!data.length)return nil;
    id envelope=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];if(![envelope isKindOfClass:NSDictionary.class])return nil;
    if(![envelope[@"payload"] isKindOfClass:NSString.class]||![envelope[@"mac"] isKindOfClass:NSString.class])return nil;
    NSData *payload=[[NSData alloc]initWithBase64EncodedString:envelope[@"payload"] options:0],*mac=[[NSData alloc]initWithBase64EncodedString:envelope[@"mac"] options:0];
    if(!payload.length||payload.length>10000||!KLSEqual(KLSMac(secret,payload),mac))return nil;
    id record=[NSJSONSerialization JSONObjectWithData:payload options:0 error:nil];
    if(![record isKindOfClass:NSDictionary.class]||![record[@"schema"] isEqual:@1]||![record[@"binding"] isEqual:binding]||![record[@"boot"] isEqual:boot])return nil;
    if(!KLSFiniteNumber(record[@"wall"])||!KLSFiniteNumber(record[@"mono"])||!KLSFiniteNumber(record[@"duration"]))return nil;
    double elapsed=KLSMono()-[record[@"mono"] doubleValue],wallElapsed=KLSWall()-[record[@"wall"] doubleValue],duration=[record[@"duration"] doubleValue];
    NSDictionary *response=KLSResponse(record[@"response"]);if(!response)return nil;
    double remaining=KLSDate(response[@"data"][@"attributes"][@"expiry"])-KLSDate(response[@"meta"][@"ts"]);
    if(!isfinite(elapsed)||!isfinite(wallElapsed)||elapsed<0||wallElapsed<0||fabs(elapsed-wallElapsed)>5||duration<=0||duration>KLSMaxAge||duration>remaining||elapsed>=duration)return nil;
    return response;
}
static NSDictionary *KLSLoad(NSString *key) {
    NSDictionary *response=KLSLoadValidated(key);
    if(!response)KLSDeleteRecord();
    return response;
}
static BOOL KLSStore(NSString *key,NSDictionary *response,NSTimeInterval wall,NSTimeInterval mono,NSString *boot) {
    NSDictionary *clean=KLSResponse(response);NSString *binding=KLSBinding(key,KLSFingerprint());
    if(!clean||!binding||!boot||![KLSBoot() isEqual:boot]||!isfinite(wall)||!isfinite(mono))return NO;
    id scope=[response[@"meta"] isKindOfClass:NSDictionary.class]?response[@"meta"][@"scope"]:nil;
    if(![scope isKindOfClass:NSDictionary.class]||![scope[@"fingerprint"] isEqual:KLSFingerprint()])return NO;
    double remaining=KLSDate(clean[@"data"][@"attributes"][@"expiry"])-KLSDate(clean[@"meta"][@"ts"]),duration=fmin(KLSMaxAge,remaining);
    double elapsed=KLSMono()-mono,wallElapsed=KLSWall()-wall;
    if(!isfinite(elapsed)||elapsed<0||elapsed>=duration||wallElapsed<0||fabs(wallElapsed-elapsed)>5)return NO;
    NSData *secret=KLSSecret(YES);if(secret.length!=32)return NO;
    NSDictionary *record=@{@"schema":@1,@"binding":binding,@"boot":boot,@"wall":@(wall),@"mono":@(mono),@"duration":@(duration),@"response":clean};
    NSData *payload=[NSJSONSerialization dataWithJSONObject:record options:NSJSONWritingSortedKeys error:nil];if(payload.length>10000)return NO;
    NSData *data=[NSJSONSerialization dataWithJSONObject:@{@"payload":[payload base64EncodedStringWithOptions:0],@"mac":[KLSMac(secret,payload) base64EncodedStringWithOptions:0]} options:0 error:nil];
    return KLSWrite(@"record",data);
}
static void KLSForget(void) {
    @synchronized(KLSLock()){KLSEpoch++;KLSCurrentBinding=nil;KLSDeleteRecord();}
}
static void KLSLogin(id client,SEL selector,NSString *key,void(^completion)(BOOL,id,id)) {
    if(!completion)return;
    __block NSDictionary *cached=nil;__block NSMutableDictionary *request=nil;__block NSUInteger cachedEpoch=0;
    NSString *binding=KLSBinding(key,KLSFingerprint()?:@"uninitialized-device")?:@"invalid-key";
    @synchronized(KLSLock()) {
        cached=KLSLoad(key);
        if(cached){KLSCurrentBinding=binding;cachedEpoch=KLSEpoch;}
        else {
            if(![KLSCurrentBinding isEqual:binding]){KLSEpoch++;KLSCurrentBinding=binding;KLSDeleteRecord();}
            for(NSMutableDictionary *p in KLSPending.allValues)if(binding&&[p[@"binding"] isEqual:binding]&&[p[@"epoch"] unsignedIntegerValue]==KLSEpoch){[p[@"callbacks"] addObject:[completion copy]];return;}
            NSString *ident=NSUUID.UUID.UUIDString;
            request=[@{@"id":ident,@"binding":binding?:@"",@"fingerprint":KLSFingerprint()?:@"",@"epoch":@(KLSEpoch),@"wall":@(KLSWall()),@"mono":@(KLSMono()),@"boot":KLSBoot()?:@"",@"callbacks":[NSMutableArray arrayWithObject:[completion copy]]} mutableCopy];
            KLSPending[ident]=request;
        }
    }
    if(cached){dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        BOOL current;@synchronized(KLSLock()){current=cachedEpoch==KLSEpoch&&[binding isEqual:KLSCurrentBinding]&&KLSLoad(key)!=nil;}
        completion(current,current?nil:@"Inicia sesión de nuevo.",current?cached:nil);
    });return;}
    void(^finished)(BOOL,id,id)=^(BOOL success,id message,id response){
        __block NSArray *callbacks;__block BOOL current;
        @synchronized(KLSLock()) {
            NSMutableDictionary *p=KLSPending[request[@"id"]];if(!p)return;
            current=[p[@"epoch"] unsignedIntegerValue]==KLSEpoch&&[p[@"binding"] isEqual:KLSCurrentBinding];
            if([p[@"fingerprint"] length]&&![p[@"fingerprint"] isEqual:KLSFingerprint()])current=NO;
            callbacks=[p[@"callbacks"] copy];[KLSPending removeObjectForKey:request[@"id"]];
            if(current){
                if(success){KLSDeleteRecord();KLSStore(key,response,[p[@"wall"] doubleValue],[p[@"mono"] doubleValue],p[@"boot"]);}
                else KLSDeleteRecord();
            }
        }
        for(void(^callback)(BOOL,id,id) in callbacks)callback(current&&success,current?message:@"La key cambió. Inicia sesión de nuevo.",current?response:nil);
    };
    ((void(*)(id,SEL,id,id))KLSOriginalLogin)(client,selector,key,[finished copy]);
}
static BOOL KLSRestore(id client,SEL selector) {
    @synchronized(KLSLock()) {
        NSString *key=KLSRememberedKey?KLSRememberedKey():nil;
        if(KLSLoad(key))return YES;
    }
    return ((BOOL(*)(id,SEL))KLSOriginalRestore)(client,selector);
}
static void KLSClear(id client,SEL selector) {
    KLSForget();((void(*)(id,SEL))KLSOriginalClear)(client,selector);
}
static BOOL KLSInstall(NSString *(*reader)(void)) {
    @synchronized(KLSLock()) {
        if(KLSOriginalLogin)return YES;
        Class cls=NSClassFromString(@"ApiClient");SEL login=NSSelectorFromString(@"loginWithKey:completion:"),restore=NSSelectorFromString(@"restoreSession"),clear=NSSelectorFromString(@"clearSession");
        Method l=class_getInstanceMethod(cls,login),r=class_getInstanceMethod(cls,restore),c=class_getInstanceMethod(cls,clear);
        if(!l||!r||!c||method_getNumberOfArguments(l)!=4||method_getNumberOfArguments(r)!=2||method_getNumberOfArguments(c)!=2)return NO;
        char lt[8]={0},rt[8]={0},ct[8]={0};method_getReturnType(l,lt,sizeof(lt));method_getReturnType(r,rt,sizeof(rt));method_getReturnType(c,ct,sizeof(ct));
        if(strcmp(lt,"v")||(strcmp(rt,"B")&&strcmp(rt,"c"))||strcmp(ct,"v"))return NO;
        KLSRememberedKey=reader;
        KLSOriginalLogin=method_setImplementation(l,(IMP)KLSLogin);
        KLSOriginalRestore=method_setImplementation(r,(IMP)KLSRestore);
        KLSOriginalClear=method_setImplementation(c,(IMP)KLSClear);
        return YES;
    }
}
