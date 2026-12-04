#import "KernalRelease.h"
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import <TargetConditionals.h>

static BOOL KUInteger(id value,NSInteger min,NSInteger max){
    return [value isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)value)!=CFBooleanGetTypeID() && [value integerValue]>=min && [value integerValue]<=max && [value isEqualToNumber:@([value integerValue])];
}
static BOOL KUMatches(NSString *value,NSString *pattern){return [value isKindOfClass:NSString.class] && [value rangeOfString:pattern options:NSRegularExpressionSearch].location!=NSNotFound;}
static NSDictionary *KUValidateConfig(id raw,NSString *bundle){
    if(![raw isKindOfClass:NSDictionary.class] || ![raw[@"schema"]isEqual:@3] || !KUInteger(raw[@"client"],1,10000000) || !KUInteger(raw[@"revision"],1,1000000))return nil;
    if(![raw[@"bundleIdentifier"]isEqual:bundle] || !KUMatches(raw[@"credential"],@"^[A-Za-z0-9_-]{43}$") || ![raw[@"origin"]isEqual:@"https://kernal-app-updates.breiner14ramirez.workers.dev"])return nil;
    if(!KUMatches(raw[@"signingPublicKey"],@"^[A-Za-z0-9_-]{87}$")||!KUMatches(raw[@"signingKeyID"],@"^[a-f0-9]{64}$"))return nil;
    if([bundle isEqual:@"com.apple.mobile.MobileHouseArrest"] &&
       (![raw[@"appVariant"]isEqual:@"ios27"]||![raw[@"revision"]isEqual:@(KERNAL_RELEASE_REVISION)]))return nil;
    return raw;
}
static NSDictionary *KUDecodeEnvelope(NSData *data,NSDictionary *config,NSString *kind,NSString *nonce){
    if(!data || data.length>16384 || !config)return nil;
    id envelope=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if(![envelope isKindOfClass:NSDictionary.class])return nil;
    NSString *payload=envelope[@"payload"],*signature=envelope[@"signature"];
    if(!KUMatches(payload,@"^[A-Za-z0-9_-]{1,12000}$")||!KUMatches(signature,@"^[A-Za-z0-9_-]{10,110}$")||![envelope[@"signature_algorithm"]isEqual:@"ECDSA_P256_SHA256_DER"]||![envelope[@"kid"]isEqual:config[@"signingKeyID"]])return nil;
    NSData*(^decode)(NSString *)=^NSData*(NSString *value){NSString *standard=[[value stringByReplacingOccurrencesOfString:@"-"withString:@"+"]stringByReplacingOccurrencesOfString:@"_"withString:@"/"];while(standard.length%4)standard=[standard stringByAppendingString:@"="];return [[NSData alloc]initWithBase64EncodedString:standard options:0];};
    NSData *publicBytes=decode(config[@"signingPublicKey"]),*signatureBytes=decode(signature);
    if(publicBytes.length!=65||((const uint8_t *)publicBytes.bytes)[0]!=4||signatureBytes.length>80)return nil;
    NSDictionary *attributes=@{(__bridge id)kSecAttrKeyType:(__bridge id)kSecAttrKeyTypeECSECPrimeRandom,(__bridge id)kSecAttrKeyClass:(__bridge id)kSecAttrKeyClassPublic,(__bridge id)kSecAttrKeySizeInBits:@256};
    SecKeyRef publicKey=SecKeyCreateWithData((__bridge CFDataRef)publicBytes,(__bridge CFDictionaryRef)attributes,NULL);
    if(!publicKey)return nil;
    BOOL verified=SecKeyVerifySignature(publicKey,kSecKeyAlgorithmECDSASignatureMessageX962SHA256,(__bridge CFDataRef)[payload dataUsingEncoding:NSUTF8StringEncoding],(__bridge CFDataRef)signatureBytes,NULL);CFRelease(publicKey);
    if(!verified)return nil;
    NSString *standard=[[payload stringByReplacingOccurrencesOfString:@"-"withString:@"+"]stringByReplacingOccurrencesOfString:@"_"withString:@"/"];
    while(standard.length%4)standard=[standard stringByAppendingString:@"="];
    NSData *decoded=[[NSData alloc]initWithBase64EncodedString:standard options:0];
    NSDictionary *body=decoded?[NSJSONSerialization JSONObjectWithData:decoded options:0 error:nil]:nil;
    if(![body isKindOfClass:NSDictionary.class] || ![body[@"schema"]isEqual:@1] || ![body[@"kind"]isEqual:kind] || ![body[@"client"]isEqual:config[@"client"]] || ![body[@"current_revision"]isEqual:config[@"revision"]] || ![body[@"bundle_id"]isEqual:config[@"bundleIdentifier"]])return nil;
    if(!KUInteger(body[@"policy_seq"],0,NSIntegerMax) || !KUInteger(body[@"latest_revision"],1,1000000) || !KUInteger(body[@"min_revision"],0,[body[@"latest_revision"]integerValue]) || !KUInteger(body[@"issued_at"],1,NSIntegerMax))return nil;
    if(!KUMatches(body[@"request_nonce"],@"^[a-fA-F0-9-]{36}$") || (nonce && ![body[@"request_nonce"]isEqual:nonce]) || !KUMatches(body[@"release_id"],@"^[a-zA-Z0-9-]{1,64}$") || !KUMatches(body[@"sha256"],@"^[a-f0-9]{64}$"))return nil;
    if([kind isEqual:@"policy"]){
        if(![body[@"mandatory"]isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)body[@"mandatory"])!=CFBooleanGetTypeID())return nil;
        if([body[@"mandatory"]boolValue]!=([config[@"revision"]integerValue]<[body[@"min_revision"]integerValue]))return nil;
    }
    return body;
}
static NSURL *KUManifestURL(NSDictionary *ticket,NSDictionary *config){
    if(!KUInteger(ticket[@"expires_at"],1,NSIntegerMax))return nil;
    NSTimeInterval now=NSDate.date.timeIntervalSince1970;
    if([ticket[@"expires_at"]doubleValue]<=now || [ticket[@"expires_at"]doubleValue]>now+120)return nil;
    NSString *raw=ticket[@"manifest_url"];
    NSURLComponents *c=[raw isKindOfClass:NSString.class]?[NSURLComponents componentsWithString:raw]:nil;
    if(![c.scheme isEqual:@"https"] || ![c.host isEqual:@"kernal-app-updates.breiner14ramirez.workers.dev"] || c.port || c.user || c.password || c.query || c.fragment || !KUMatches(c.percentEncodedPath,@"^/m/[A-Za-z0-9_-]{43}$"))return nil;
    return c.URL;
}
static NSURL *KUInstallerURL(NSURL *manifest){
    if(!manifest)return nil;
    NSURLComponents *c=[NSURLComponents componentsWithString:@"itms-services://"];
    c.queryItems=@[[NSURLQueryItem queryItemWithName:@"action"value:@"download-manifest"],[NSURLQueryItem queryItemWithName:@"url"value:manifest.absoluteString]];
    return c.URL;
}

@interface KUPolicyStore:NSObject
@property(nonatomic,copy)NSDictionary *config;
@property(nonatomic,copy)NSDictionary *policy;
@property(nonatomic,copy)NSString *cachePath;
-(instancetype)initWithConfig:(NSDictionary *)config path:(NSString *)path;
-(BOOL)accept:(NSData *)data nonce:(NSString *)nonce;
-(BOOL)blocked;
@end
@implementation KUPolicyStore
-(instancetype)initWithConfig:(NSDictionary *)config path:(NSString *)path{
    if(!(self=[super init]))return nil;_config=config;_cachePath=path;
    NSDictionary *cached=KUDecodeEnvelope([NSData dataWithContentsOfFile:path],config,@"policy",nil);
    if(cached)_policy=cached;
    return self;
}
-(BOOL)accept:(NSData *)data nonce:(NSString *)nonce{
    NSDictionary *incoming=KUDecodeEnvelope(data,self.config,@"policy",nonce);if(!incoming)return NO;
    if(self.policy){
        if([incoming[@"policy_seq"]longLongValue]<[self.policy[@"policy_seq"]longLongValue])return NO;
        if([incoming[@"policy_seq"]isEqual:self.policy[@"policy_seq"]] && (![incoming[@"release_id"]isEqual:self.policy[@"release_id"]] || ![incoming[@"min_revision"]isEqual:self.policy[@"min_revision"]] || ![incoming[@"latest_revision"]isEqual:self.policy[@"latest_revision"]]))return NO;
    }
    NSTimeInterval age=NSDate.date.timeIntervalSince1970-[incoming[@"issued_at"]doubleValue];if(age<(-86400)||age>300)return NO;
    self.policy=incoming;
    NSString *directory=self.cachePath.stringByDeletingLastPathComponent;
    [NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:nil];
    NSDataWritingOptions options=NSDataWritingAtomic;
#if TARGET_OS_IOS
    options|=NSDataWritingFileProtectionComplete;
#endif
    [data writeToFile:self.cachePath options:options error:nil];
    [NSFileManager.defaultManager setAttributes:@{NSFilePosixPermissions:@0600}ofItemAtPath:self.cachePath error:nil];
    [[NSURL fileURLWithPath:self.cachePath]setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    return YES;
}
-(BOOL)blocked{
    if(!self.policy || [self.policy[@"mandatory"]boolValue])return YES;
    NSTimeInterval age=NSDate.date.timeIntervalSince1970-[self.policy[@"issued_at"]doubleValue];
    return age<(-300)||age>21600;
}
@end
