#import "BundleIntegrity.m"
static NSUInteger checks;
static void Check(BOOL ok){if(!ok){fprintf(stderr,"PROFILE_LAYOUT_FAILURE_%lu\n",(unsigned long)checks);exit(2);}checks++;}
static NSString *Hex(NSData *data){NSData *hash=KIHash(data);NSMutableString *s=NSMutableString.new;const unsigned char *p=hash.bytes;for(NSUInteger i=0;i<hash.length;i++)[s appendFormat:@"%02x",p[i]];return s;}
static NSString *B64(NSData *data){return[[[data base64EncodedStringWithOptions:0]stringByReplacingOccurrencesOfString:@"+"withString:@"-"]stringByReplacingOccurrencesOfString:@"/"withString:@"_"];}
int main(){@autoreleasepool{
 NSString *root=[NSTemporaryDirectory()stringByAppendingPathComponent:NSUUID.UUID.UUIDString];NSFileManager *fm=NSFileManager.defaultManager;[fm createDirectoryAtPath:root withIntermediateDirectories:YES attributes:nil error:nil];
 NSDictionary *cfg=@{@"client":@1000001,@"recipientBinding":[@"a"stringByPaddingToLength:64 withString:@"a"startingAtIndex:0],@"appVariant":@"ios27"};[cfg writeToFile:[root stringByAppendingPathComponent:@"KernalUpdate.plist"]atomically:YES];
 [@{@"CFBundleVersion":@"27545.64"}writeToFile:[root stringByAppendingPathComponent:@"Info.plist"]atomically:YES];
 NSArray *paths=@[@"embedded.mobileprovision",@"PlugIns/Sharing.appex/embedded.mobileprovision",@"PlugIns/KernalTunnel.appex/embedded.mobileprovision",@"PlugIns/KernalPairingIsland.appex/embedded.mobileprovision"];
 NSMutableDictionary *profiles=NSMutableDictionary.new;
 for(NSString *name in paths){NSString *path=[root stringByAppendingPathComponent:name];[fm createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];NSData *bytes=[[@"FIXTURE_ONLY_"stringByAppendingString:name]dataUsingEncoding:NSUTF8StringEncoding];[bytes writeToFile:path atomically:YES];profiles[name]=Hex(bytes);}
 // Ephemeral test key, only in memory. No owner key, certificate, client credential or provider.
 SecKeyRef key=SecKeyCreateRandomKey((__bridge CFDictionaryRef)@{(__bridge id)kSecAttrKeyType:(__bridge id)kSecAttrKeyTypeECSECPrimeRandom,(__bridge id)kSecAttrKeySizeInBits:@256},NULL);Check(key!=NULL);SecKeyRef pub=SecKeyCopyPublicKey(key);NSData *public=CFBridgingRelease(SecKeyCopyExternalRepresentation(pub,NULL));CFRelease(pub);
 NSUInteger count=0;NSString *digest=KIDigest(root,&count);Check(digest.length==64);
 NSMutableDictionary *body=[@{@"schema":@1,@"client":@1000001,@"revision":@64,@"appVariant":@"ios27",@"bundle":@"com.apple.mobile.MobileHouseArrest",@"recipientBinding":cfg[@"recipientBinding"],@"digest":digest,@"files":@(count),@"profiles":profiles}mutableCopy];
 NSData *(^seal)(NSDictionary*)=^NSData*(NSDictionary *b){NSData *raw=[NSJSONSerialization dataWithJSONObject:b options:NSJSONWritingSortedKeys error:nil];NSMutableData *message=[NSMutableData dataWithData:[@"KERNAL-BUNDLE-INTEGRITY-V1\n"dataUsingEncoding:NSUTF8StringEncoding]];[message appendData:raw];NSData *sig=CFBridgingRelease(SecKeyCreateSignature(key,kSecKeyAlgorithmECDSASignatureMessageX962SHA256,(__bridge CFDataRef)message,NULL));return[NSJSONSerialization dataWithJSONObject:@{@"payload":B64(raw),@"signature":B64(sig)}options:0 error:nil];};
 BOOL report=YES;NSData *valid=seal(body);Check(KIVerifyEx(root,valid,public,64,@"com.apple.mobile.MobileHouseArrest",&report)&&!report);
 for(NSString *name in paths){NSMutableDictionary *missing=profiles.mutableCopy;[missing removeObjectForKey:name];body[@"profiles"]=missing;Check(!KIVerifyEx(root,seal(body),public,64,@"com.apple.mobile.MobileHouseArrest",NULL));}
 NSMutableDictionary *extra=profiles.mutableCopy;extra[@"PlugIns/Foreign.appex/embedded.mobileprovision"]=profiles[paths[0]];body[@"profiles"]=extra;Check(!KIVerifyEx(root,seal(body),public,64,@"com.apple.mobile.MobileHouseArrest",NULL));
 NSMutableDictionary *foreign=profiles.mutableCopy;foreign[@"PlugIns/Foreign.appex/embedded.mobileprovision"]=foreign[paths[3]];[foreign removeObjectForKey:paths[3]];body[@"profiles"]=foreign;Check(!KIVerifyEx(root,seal(body),public,64,@"com.apple.mobile.MobileHouseArrest",NULL));
 body[@"profiles"]=profiles;NSString *widget=[root stringByAppendingPathComponent:paths[3]];NSData *original=[NSData dataWithContentsOfFile:widget];[@"CHANGED"writeToFile:widget atomically:YES encoding:NSUTF8StringEncoding error:nil];report=NO;Check(!KIVerifyEx(root,valid,public,64,@"com.apple.mobile.MobileHouseArrest",&report)&&report);[original writeToFile:widget atomically:YES];
 Check(KIVerify(root,valid,public,64,@"com.apple.mobile.MobileHouseArrest"));
 body[@"revision"]=@63;Check(!KIVerify(root,seal(body),public,64,@"com.apple.mobile.MobileHouseArrest"));body[@"revision"]=@64;
 body[@"client"]=@1000002;Check(!KIVerify(root,seal(body),public,64,@"com.apple.mobile.MobileHouseArrest"));body[@"client"]=@1000001;
 Check(!KIVerify(root,valid,public,64,@"foreign.bundle"));
 [fm removeItemAtPath:root error:nil];CFRelease(key);printf("PROFILE_LAYOUT_R64_PASS %lu\n",(unsigned long)checks);return 0;
}}
