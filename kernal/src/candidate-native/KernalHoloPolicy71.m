// Exact new resources only. Legacy source and destination decisions remain
// in the original bridge, including its existing backup validation.
#import <Foundation/Foundation.h>
#import <CommonCrypto/CommonDigest.h>
#import <dlfcn.h>
static NSDictionary *KHPHashes(void){return @{
 @"Shaders/shader3/shaders.P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D":@"3591ac5b6a78bbb43cd1ee6aa543f13b8330b3ba674e6f287c5e063d34e40890",
 @"Shaders/shader4/shaders.P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D":@"1c0f7cc047d5be5046fe3a1a5ab43fc8b67755a2aa33bf9a0743e2ea51ba6cc4",
 @"Shaders/shader5/shaders.P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D":@"89014e24765130fe0e17ee8f56661107dfe2f5fb6e1667b670588527aec39619",
 @"Shaders/shader6/shaders.P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D":@"e60ffd113075a2f6f58cfd09662f1a482df080a0a540941b422bc2f3dcac6da8",
 @"Shaders/shader7/shaders.P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D":@"a43e51b3d3f8e81093d263521c99e96685eb9417ce9e55ca6b24f51b0b867cf9"};}
static NSString *KHPDigest(NSString *path){
 NSData *data=[NSData dataWithContentsOfFile:path];if(data.length!=1486274)return nil;
 unsigned char bytes[CC_SHA256_DIGEST_LENGTH];CC_SHA256(data.bytes,(CC_LONG)data.length,bytes);
 NSMutableString *result=[NSMutableString stringWithCapacity:64];for(int i=0;i<CC_SHA256_DIGEST_LENGTH;i++)[result appendFormat:@"%02x",bytes[i]];return result;
}
// -1 delegates to the unchanged legacy validator; 0 rejects; 1 accepts.
__attribute__((visibility("default"))) int KernalAssetSourceDecision71(NSString *source,NSString *key,NSString **error){
 if(![source isKindOfClass:NSString.class]||![key isEqualToString:@"weapon"])return -1;
 NSString *root=NSBundle.mainBundle.bundlePath.stringByStandardizingPath;
 for(NSString *relative in KHPHashes()){
  if(![source.stringByStandardizingPath isEqualToString:[root stringByAppendingPathComponent:relative]])continue;
  BOOL okay=[source.stringByResolvingSymlinksInPath hasPrefix:[root.stringByResolvingSymlinksInPath stringByAppendingString:@"/"]]&&[KHPDigest(source)isEqualToString:KHPHashes()[relative]];
  if(!okay&&error)*error=@"SOURCE-INTEGRITY-008: archivo de origen no autorizado.";
  return okay?1:0;
 }
 return -1;
}
__attribute__((visibility("default"))) BOOL KernalAdditionalAssetSourcesValid71(NSString **error){
 for(NSString *relative in KHPHashes())if(KernalAssetSourceDecision71([NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:relative],@"weapon",error)!=1)return NO;
 return YES;
}
__attribute__((visibility("default"))) NSString *KernalMappedAssetTarget71(NSString *target){
 if(![target isKindOfClass:NSString.class]||![target isEqualToString:target.stringByStandardizingPath])return target;
 void *handle=dlopen("@executable_path/Frameworks/KernalCompat.framework/KernalCompat",RTLD_NOW);
 const char *(*container)(void)=handle?dlsym(handle,"KCCurrentContainerPath"):NULL;
 const char *raw=container?container():NULL;NSString *root=raw?[NSString stringWithUTF8String:raw]:nil;
 if(handle)dlclose(handle);if(!root.length)return target;
 for(int kind=0;kind<2;kind++){
  const char *relative=KernalConfiguredAssetRelativePath(kind);if(!relative)continue;
  NSString *route=[NSString stringWithUTF8String:relative];
  if(!KGRPath(route,kind==1))continue;
  if([target isEqualToString:[root stringByAppendingPathComponent:route]])return[root stringByAppendingPathComponent:kind?KGRWeapon:KGRNeck];
 }
 return target;
}
