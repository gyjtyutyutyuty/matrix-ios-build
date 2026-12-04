#import "KernalRoutesR52.m"
static NSString *testRoot,*lastWrite,*lastRestore;
static BOOL restorationAllowed=YES,oldLocatorMissing=NO;
@interface AssetManager:NSObject
-(NSString *)fullPathForFileKey:(NSString *)key;
-(NSString *)resolvedCacheTargetPath;
-(NSString *)freeFireDataContainer;
-(BOOL)replaceFileKey:(NSString *)key withDownloadedFile:(NSString *)file error:(NSError **)error;
-(BOOL)restoreOriginalForFileKey:(NSString *)key error:(NSError **)error;
-(BOOL)replaceShaderForOption:(NSInteger)option error:(NSError **)error;
-(BOOL)replaceCacheResForZone:(NSString *)zone error:(NSError **)error;
@end
@implementation AssetManager
-(NSString *)freeFireDataContainer{return testRoot;}
-(NSString *)fullPathForFileKey:(NSString *)key{if(oldLocatorMissing&&[key isEqual:@"cache_res"])return nil;return [testRoot stringByAppendingPathComponent:[key isEqual:@"shaders"]?KGRWeapon:[key isEqual:@"cache_res"]?KGRNeck:@"untouched"];
}
-(NSString *)resolvedCacheTargetPath{return [self fullPathForFileKey:@"cache_res"];}
-(BOOL)replaceFileKey:(NSString *)key withDownloadedFile:(NSString *)file error:(NSError **)error{lastWrite=[self fullPathForFileKey:key];return lastWrite!=nil;}
-(BOOL)restoreOriginalForFileKey:(NSString *)key error:(NSError **)error{lastRestore=[self fullPathForFileKey:key];return restorationAllowed&&lastRestore!=nil;}
-(BOOL)replaceShaderForOption:(NSInteger)option error:(NSError **)error{return [self replaceFileKey:@"shaders"withDownloadedFile:@"fixture"error:error];}
-(BOOL)replaceCacheResForZone:(NSString *)zone error:(NSError **)error{return [self replaceFileKey:@"cache_res"withDownloadedFile:@"fixture"error:error];}
@end
static int count=0;
static void Check(BOOL good,NSString *label){count++;if(!good){fprintf(stderr,"FAILED %s\n",label.UTF8String);exit(1);}}
static void File(NSString *relative){NSString *path=[testRoot stringByAppendingPathComponent:relative];[NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];[@"fixture"writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];}
int main(){@autoreleasepool{
    NSString *folder=[NSTemporaryDirectory()stringByAppendingPathComponent:NSUUID.UUID.UUIDString];testRoot=[folder stringByAppendingPathComponent:@"game"];NSString *state=[folder stringByAppendingPathComponent:@"private/routes.dat"];NSData *key=[@"01234567890123456789012345678901"dataUsingEncoding:NSUTF8StringEncoding];
    NSString *w=[KGRWeapon.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"shaders.NEW~3D"],*n=[KGRNeck.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"assetindexer.NEW~3D"];
    File(KGRWeapon);File(KGRNeck);File(w);File(n);
    KGRShared=[[KGRStore alloc]initWithPath:state key:key];KGRInstall();AssetManager *manager=AssetManager.new;
    Check(KGRShared.valid,@"fresh authenticated store");
    NSDictionary *config=@{@"version":@1,@"weapon_path":w,@"neck_path":n,@"updated_at":@1790000000};
    Check([KGRShared accept:config],@"accept trusted config");Check([[KGRShared route:@"shaders"]isEqual:KGRWeapon],@"migration pins original");
    Check([manager restoreOriginalForFileKey:@"cache_res"error:nil],@"restore original neck");
    Check([[KGRShared route:@"cache_res"]isEqual:KGRNeck],@"do not switch halfway");
    KGRShared=[[KGRStore alloc]initWithPath:state key:key];Check(KGRShared.valid&&KGRShared.restoredKeys.count==1,@"restart mid restore");
    Check([manager restoreOriginalForFileKey:@"shaders"error:nil],@"restore original weapon");
    Check([[manager fullPathForFileKey:@"shaders"]isEqual:[testRoot stringByAppendingPathComponent:w]],@"new weapon destination");
    Check([[manager resolvedCacheTargetPath]isEqual:[testRoot stringByAppendingPathComponent:n]],@"new neck destination");
    oldLocatorMissing=YES;Check([[manager resolvedCacheTargetPath]hasSuffix:n],@"renamed original cache locator unavailable");oldLocatorMissing=NO;
    Check([manager replaceShaderForOption:7 error:nil]&&[lastWrite hasSuffix:w],@"original shader writer uses configured destination");
    Check([manager replaceCacheResForZone:@"neck"error:nil]&&[lastWrite hasSuffix:n],@"original neck writer uses configured destination");
    const char *head=KernalConfiguredAssetRelativePath(0);const char *weapon=KernalConfiguredAssetRelativePath(1);Check(head&&weapon&&!strcmp(head,n.UTF8String)&&!strcmp(weapon,w.UTF8String),@"independent stable resolver buffers");
    NSDictionary *second=@{@"version":@2,@"weapon_path":KGRWeapon,@"neck_path":KGRNeck,@"updated_at":@1790000001};Check([KGRShared accept:second],@"receive next version while active");
    Check([[manager fullPathForFileKey:@"shaders"]hasSuffix:w],@"applied route retained");restorationAllowed=NO;Check(![manager restoreOriginalForFileKey:@"shaders"error:nil],@"failed restore");
    restorationAllowed=YES;Check([manager restoreOriginalForFileKey:@"cache_res"error:nil]&&[lastRestore hasSuffix:n],@"old neck restoration");
    Check([[manager fullPathForFileKey:@"cache_res"]hasSuffix:n],@"both pins retained until complete");
    Check([manager restoreOriginalForFileKey:@"shaders"error:nil]&&[lastRestore hasSuffix:w],@"old weapon restoration");
    Check([[manager fullPathForFileKey:@"shaders"]hasSuffix:KGRWeapon],@"switch only after complete restoration");
    Check(![KGRShared accept:config],@"reject stale configuration");NSMutableDictionary *bad=second.mutableCopy;bad[@"weapon_path"]=@"../evil";Check(![KGRShared accept:bad],@"reject traversal");bad=second.mutableCopy;bad[@"neck_path"]=w;Check(![KGRShared accept:bad],@"reject swapped destinations");
    bad=second.mutableCopy;bad[@"updated_at"]=@YES;Check(![KGRShared accept:bad],@"reject boolean timestamp");
    NSString *activation=[folder stringByAppendingPathComponent:@"KERNAL/ActivationOrder-v1.plist"];
    Check(KGRInactive(folder),@"fresh activation guard is inactive");[NSFileManager.defaultManager createDirectoryAtPath:activation.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];[@{@"version":@1,@"state":@"active"}writeToFile:activation atomically:YES];Check(!KGRInactive(folder),@"active migration preserves pins");[@{@"version":@1,@"state":@"uncertain"}writeToFile:activation atomically:YES];Check(!KGRInactive(folder),@"uncertain migration preserves pins");[@{@"version":@1,@"state":@"inactive"}writeToFile:activation atomically:YES];Check(KGRInactive(folder),@"confirmed inactive migration can adopt paths");
    Check([[manager fullPathForFileKey:@"other"]hasSuffix:@"untouched"],@"unrelated paths unchanged");
    NSString *backup=[[testRoot stringByAppendingPathComponent:KGRWeapon]stringByAppendingString:@".backup"];[NSFileManager.defaultManager createSymbolicLinkAtPath:backup withDestinationPath:@"/tmp"error:nil];Check([manager fullPathForFileKey:@"shaders"]==nil,@"reject backup symlink");[NSFileManager.defaultManager removeItemAtPath:backup error:nil];
    NSString *file=[testRoot stringByAppendingPathComponent:KGRWeapon];[NSFileManager.defaultManager removeItemAtPath:file error:nil];[NSFileManager.defaultManager createSymbolicLinkAtPath:file withDestinationPath:@"/etc/hosts"error:nil];Check([manager fullPathForFileKey:@"shaders"]==nil,@"reject target symlink");
    [@"tampered"writeToFile:state atomically:YES encoding:NSUTF8StringEncoding error:nil];KGRShared=[[KGRStore alloc]initWithPath:state key:key];Check(!KGRShared.valid&&![manager replaceCacheResForZone:@"neck"error:nil]&&KernalConfiguredAssetRelativePath(0)==NULL,@"tampered journal fails closed");
    // Remove only this fixture's newly-created temporary tree.
    [NSFileManager.defaultManager removeItemAtPath:folder error:nil];printf("ROUTES_R52_PASS cases=%d real_network=0 game_writes=0\n",count);
}}
