#import "KernalRelease.h"
// Resource and functional-code integrity. This does not detect copying a file.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import <CommonCrypto/CommonDigest.h>
#import <sys/stat.h>
#import <mach-o/loader.h>
#import <mach-o/fat.h>
#import <libkern/OSByteOrder.h>

static NSData *KIHash(NSData *data){unsigned char h[CC_SHA256_DIGEST_LENGTH];CC_SHA256(data.bytes,(CC_LONG)data.length,h);return [NSData dataWithBytes:h length:sizeof(h)];}
static BOOL KIRange(NSUInteger off,NSUInteger length,NSUInteger total){return off<=total&&length<=total-off;}
static uint32_t KI32(const uint8_t *p){uint32_t v;memcpy(&v,p,4);return OSSwapLittleToHostInt32(v);}
static uint64_t KI64(const uint8_t *p){uint64_t v;memcpy(&v,p,8);return OSSwapLittleToHostInt64(v);}
static void KIAdd32(NSMutableData *d,uint32_t n){n=OSSwapHostToBigInt32(n);[d appendBytes:&n length:4];}
static void KIAdd64(NSMutableData *d,uint64_t n){n=OSSwapHostToBigInt64(n);[d appendBytes:&n length:8];}
static NSData *KIMachO(NSData *data,BOOL *recognized,NSUInteger depth){
    const uint8_t *p=data.bytes;NSUInteger len=data.length;*recognized=NO;if(len<4)return nil;
    uint32_t magic=KI32(p);BOOL fat=magic==FAT_MAGIC||magic==FAT_CIGAM||magic==FAT_MAGIC_64||magic==FAT_CIGAM_64;
    if(fat){
        *recognized=YES;if(depth||len<8)return nil;
        BOOL wide=magic==FAT_MAGIC_64||magic==FAT_CIGAM_64;BOOL big=p[0]==0xca;
        uint32_t count=KI32(p+4);if(big)count=OSSwapInt32(count);
        NSUInteger stride=wide?32:20;if(!count||count>32||!KIRange(8,count*stride,len))return nil;
        NSMutableData *out=[NSMutableData dataWithBytes:"F"length:1];KIAdd32(out,count);
        for(NSUInteger i=0;i<count;i++){
            const uint8_t *row=p+8+i*stride;uint64_t off=wide?KI64(row+8):KI32(row+8),size=wide?KI64(row+16):KI32(row+12);
            if(big){off=wide?OSSwapInt64(off):OSSwapInt32((uint32_t)off);size=wide?OSSwapInt64(size):OSSwapInt32((uint32_t)size);}
            if(!KIRange(off,size,len))return nil;BOOL rec=NO;NSData *part=KIMachO([data subdataWithRange:NSMakeRange(off,size)],&rec,depth+1);
            if(!rec||!part)return nil;[out appendData:part];
        }return KIHash(out);
    }
    if(magic!=MH_MAGIC_64&&magic!=MH_MAGIC)return nil;*recognized=YES;BOOL wide=magic==MH_MAGIC_64;
    NSUInteger cursor=wide?32:28;if(len<cursor)return nil;uint32_t count=KI32(p+16),commands=KI32(p+20);
    if(!count||count>4096||!KIRange(cursor,commands,len))return nil;NSUInteger end=cursor+commands;
    NSMutableData *out=[NSMutableData dataWithBytes:"M"length:1];KIAdd32(out,KI32(p+4));KIAdd32(out,KI32(p+8));
    for(uint32_t c=0;c<count;c++){
        if(!KIRange(cursor,8,end))return nil;uint32_t cmd=KI32(p+cursor),length=KI32(p+cursor+4);
        if(length<8||!KIRange(cursor,length,end))return nil;
        if(cmd==(wide?LC_SEGMENT_64:LC_SEGMENT)){
            NSUInteger start=wide?72:56,stride=wide?80:68;if(length<start)return nil;
            uint32_t n=KI32(p+cursor+(wide?64:48));if(n>(length-start)/stride)return nil;
            for(uint32_t i=0;i<n;i++){
                const uint8_t *s=p+cursor+start+i*stride;uint64_t size=wide?KI64(s+40):KI32(s+36);uint32_t off=KI32(s+(wide?48:40)),flags=KI32(s+(wide?64:56));
                uint32_t type=flags&255;if(type==1||type==12||type==18||strncmp((const char *)s+16,"__LINKEDIT",16)==0)continue;
                if(!KIRange(off,size,len))return nil;[out appendBytes:s+16 length:16];[out appendBytes:s length:16];KIAdd64(out,size);[out appendData:KIHash([data subdataWithRange:NSMakeRange(off,size)])];
            }
        }
        if(cmd==LC_LOAD_DYLIB||cmd==LC_LOAD_WEAK_DYLIB||cmd==LC_REEXPORT_DYLIB||cmd==LC_LOAD_UPWARD_DYLIB||cmd==LC_LAZY_LOAD_DYLIB||cmd==LC_ID_DYLIB||cmd==LC_RPATH){
            if(length<12)return nil;uint32_t off=KI32(p+cursor+8);if(off<12||off>=length)return nil;
            const char *v=(const char *)p+cursor+off;NSUInteger size=strnlen(v,length-off);if(size==length-off)return nil;
            [out appendBytes:"L"length:1];KIAdd32(out,cmd);KIAdd32(out,(uint32_t)size);[out appendBytes:v length:size];
        }cursor+=length;
    }
    return cursor==end?KIHash(out):nil;
}
static BOOL KIExcluded(NSString *name){return [name isEqual:@"KernalIntegrity.dat"]||[name.pathComponents containsObject:@"_CodeSignature"]||[name.lastPathComponent isEqual:@"embedded.mobileprovision"];}
static NSString *KIDigest(NSString *root,NSUInteger *count){
    NSFileManager *fm=NSFileManager.defaultManager;NSDirectoryEnumerator *e=[fm enumeratorAtPath:root];if(!e)return nil;NSMutableArray *files=NSMutableArray.new;
    for(NSString *name in e){NSDictionary *attrs=[e fileAttributes];NSString *type=attrs[NSFileType];if(KIExcluded(name)){if([type isEqual:NSFileTypeDirectory])[e skipDescendants];continue;}if([type isEqual:NSFileTypeSymbolicLink])return nil;if([type isEqual:NSFileTypeRegular])[files addObject:name];else if(![type isEqual:NSFileTypeDirectory])return nil;}
    [files sortUsingComparator:^NSComparisonResult(NSString *a,NSString *b){return [a compare:b options:NSLiteralSearch];}];
    CC_SHA256_CTX ctx;CC_SHA256_Init(&ctx);*count=0;
    for(NSString *name in files){@autoreleasepool{
        NSString *path=[root stringByAppendingPathComponent:name];struct stat before,after;
        if(lstat(path.fileSystemRepresentation,&before)||!S_ISREG(before.st_mode)||before.st_size<0||before.st_size>128*1024*1024)return nil;
        NSData *data=[NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];if(!data||lstat(path.fileSystemRepresentation,&after)||before.st_ino!=after.st_ino||before.st_size!=after.st_size||before.st_mtimespec.tv_sec!=after.st_mtimespec.tv_sec||before.st_mtimespec.tv_nsec!=after.st_mtimespec.tv_nsec)return nil;
        BOOL recognized=NO;NSData *hash=KIMachO(data,&recognized,0);if(recognized&&!hash)return nil;if(!recognized)hash=KIHash(data);
        NSData *bytes=[name dataUsingEncoding:NSUTF8StringEncoding];CC_SHA256_Update(&ctx,bytes.bytes,(CC_LONG)bytes.length);uint8_t zero=0;CC_SHA256_Update(&ctx,&zero,1);CC_SHA256_Update(&ctx,hash.bytes,(CC_LONG)hash.length);(*count)++;
    }}unsigned char h[32];CC_SHA256_Final(h,&ctx);NSMutableString *hex=NSMutableString.new;for(NSUInteger i=0;i<32;i++)[hex appendFormat:@"%02x",h[i]];return hex;
}
static NSData *KIBase64(NSString *text){if(![text isKindOfClass:NSString.class]||text.length>8192)return nil;NSString *s=[[text stringByReplacingOccurrencesOfString:@"-"withString:@"+"]stringByReplacingOccurrencesOfString:@"_"withString:@"/"];while(s.length%4)s=[s stringByAppendingString:@"="];return [[NSData alloc]initWithBase64EncodedString:s options:0];}
// This small hook occupies executable alignment padding, which is not
// part of the historical functional-section digest. Bind it to a regular
// owner-signed bundle resource and check it on every native integrity gate.
static BOOL KIHoloBridgePayload71(NSString *root){
 NSData *expected=[NSData dataWithContentsOfFile:[root stringByAppendingPathComponent:@"KernalHoloBridge71.dat"]];
 NSString *bridgePath=@"Frameworks/KernalCompat.framework/KernalCompat";
 NSDictionary *candidateConfig=[NSDictionary dictionaryWithContentsOfFile:[root stringByAppendingPathComponent:@"KernalUpdate.plist"]];
 NSDictionary *candidateInfo=[NSDictionary dictionaryWithContentsOfFile:[root stringByAppendingPathComponent:@"Info.plist"]];
 if([candidateConfig[@"client"]isEqual:@5501743]&&[candidateInfo[@"CFBundleVersion"]isEqual:@"27545.89.18"])bridgePath=@"Frameworks/KernalCompatLegacy.framework/KernalCompatLegacy";
 NSData *bridge=[NSData dataWithContentsOfFile:[root stringByAppendingPathComponent:bridgePath]options:NSDataReadingMappedIfSafe error:nil];
 return expected.length==394&&KIRange(19386176,394,bridge.length)&&[[bridge subdataWithRange:NSMakeRange(19386176,394)]isEqualToData:expected];
}
static BOOL KIVerifyEx(NSString *root,NSData *envelope,NSData *publicKey,NSInteger revision,NSString *bundle,BOOL *reportable){
    if(reportable)*reportable=NO;
    if(!envelope.length||envelope.length>4096||publicKey.length!=65)return NO;
    NSDictionary *outer=[NSJSONSerialization JSONObjectWithData:envelope options:0 error:nil];if(![outer isKindOfClass:NSDictionary.class])return NO;
    NSData *raw=KIBase64(outer[@"payload"]),*sig=KIBase64(outer[@"signature"]);if(!raw.length||!sig.length)return NO;
    NSMutableData *message=[NSMutableData dataWithData:[@"KERNAL-BUNDLE-INTEGRITY-V1\n"dataUsingEncoding:NSUTF8StringEncoding]];[message appendData:raw];
    NSDictionary *attrs=@{(__bridge id)kSecAttrKeyType:(__bridge id)kSecAttrKeyTypeECSECPrimeRandom,(__bridge id)kSecAttrKeyClass:(__bridge id)kSecAttrKeyClassPublic,(__bridge id)kSecAttrKeySizeInBits:@256};
    SecKeyRef key=SecKeyCreateWithData((__bridge CFDataRef)publicKey,(__bridge CFDictionaryRef)attrs,NULL);if(!key)return NO;
    BOOL valid=SecKeyVerifySignature(key,kSecKeyAlgorithmECDSASignatureMessageX962SHA256,(__bridge CFDataRef)message,(__bridge CFDataRef)sig,NULL);CFRelease(key);if(!valid){if(reportable)*reportable=YES;return NO;}
    NSDictionary *body=[NSJSONSerialization JSONObjectWithData:raw options:0 error:nil];
    if(![body isKindOfClass:NSDictionary.class]||![body[@"schema"]isEqual:@1]||![body[@"client"]isKindOfClass:NSNumber.class]||CFGetTypeID((__bridge CFTypeRef)body[@"client"])==CFBooleanGetTypeID()||[body[@"client"]integerValue]<1000000||[body[@"client"]integerValue]>9999999||![body[@"client"]isEqual:@([body[@"client"]integerValue])]||![body[@"revision"]isEqual:@(revision)]||![body[@"bundle"]isEqual:bundle]||![body[@"digest"]isKindOfClass:NSString.class]||![body[@"files"]isKindOfClass:NSNumber.class])return NO;
    NSDictionary *cfg=[NSDictionary dictionaryWithContentsOfFile:[root stringByAppendingPathComponent:@"KernalUpdate.plist"]];
    if(![body[@"client"]isEqual:cfg[@"client"]]||![body[@"recipientBinding"]isKindOfClass:NSString.class]||![body[@"recipientBinding"]isEqual:cfg[@"recipientBinding"]]||[body[@"recipientBinding"]rangeOfString:@"^[a-f0-9]{64}$"options:NSRegularExpressionSearch].location==NSNotFound)return NO;
    if(revision==KERNAL_RELEASE_REVISION){
        NSDictionary *info=[NSDictionary dictionaryWithContentsOfFile:[root stringByAppendingPathComponent:@"Info.plist"]];
        if(![body[@"appVariant"]isEqual:@"ios27"]||![cfg[@"appVariant"]isEqual:@"ios27"]||![info[@"CFBundleVersion"]isEqual:KERNAL_RELEASE_BUILD])return NO;
    }
    NSDictionary *profiles=body[@"profiles"];
    if(![profiles isKindOfClass:NSDictionary.class]||profiles.count!=4)return NO;
    NSSet *expected=[NSSet setWithArray:@[@"embedded.mobileprovision",@"PlugIns/Sharing.appex/embedded.mobileprovision",@"PlugIns/KernalTunnel.appex/embedded.mobileprovision",@"PlugIns/KernalPairingIsland.appex/embedded.mobileprovision"]];
    if(![[NSSet setWithArray:profiles.allKeys]isEqual:expected])return NO;
    for(NSString *name in expected){
        NSData *bytes=[NSData dataWithContentsOfFile:[root stringByAppendingPathComponent:name]];
        if(!bytes.length)return NO;NSData *hashed=KIHash(bytes);const unsigned char *v=hashed.bytes;NSMutableString *hex=NSMutableString.new;for(NSUInteger i=0;i<hashed.length;i++)[hex appendFormat:@"%02x",v[i]];
        if(![profiles[name]isEqual:hex]){if(reportable)*reportable=YES;return NO;}
    }
    NSUInteger count=0;NSString *digest=KIDigest(root,&count);BOOL matches=digest&&[body[@"digest"]isEqual:digest]&&[body[@"files"]unsignedIntegerValue]==count;
    if(matches&&revision==89&&!KIHoloBridgePayload71(root))matches=NO;
    if(reportable)*reportable=digest!=nil&&!matches;return matches;
}
static BOOL KIVerify(NSString *root,NSData *envelope,NSData *publicKey,NSInteger revision,NSString *bundle){return KIVerifyEx(root,envelope,publicKey,revision,bundle,NULL);}
static BOOL KIProductionVerifyReportable(BOOL *reportable){
    // Public trust anchor is pinned in code, never read from an editable config.
    NSData *pub=KIBase64(@"BNpoUojvh1TcupkH0L3iKQdMt4LTp6A6fWvzKZz0lW6SfvxzbRzbRL6rrWLWtQFnHcclFmLOOA_DTqj_oZ8rj8g");
    NSBundle *bundle=NSBundle.mainBundle;return KIVerifyEx(bundle.bundlePath,[NSData dataWithContentsOfFile:[bundle.bundlePath stringByAppendingPathComponent:@"KernalIntegrity.dat"]],pub,KERNAL_RELEASE_REVISION,@"com.apple.mobile.MobileHouseArrest",reportable);
}

static BOOL KIProductionVerify(void){return KIProductionVerifyReportable(NULL);}
