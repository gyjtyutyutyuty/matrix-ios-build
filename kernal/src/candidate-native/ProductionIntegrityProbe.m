// Test harness only: redirects NSBundle.mainBundle to extracted app bytes.
// Calls the exact production entry. No revision/public key/validity injected.
#import <objc/runtime.h>
#import "BundleIntegrity.m"
@interface KIProbeBundle:NSObject
@property(nonatomic,copy)NSString *path;
@end
@implementation KIProbeBundle
-(NSString*)bundlePath{return self.path;}
-(NSString*)bundleIdentifier{return[NSDictionary dictionaryWithContentsOfFile:[self.path stringByAppendingPathComponent:@"Info.plist"]][@"CFBundleIdentifier"];}
@end
static KIProbeBundle *KIProbeCurrent;
static id KIProbeMainBundle(id obj,SEL selector){return KIProbeCurrent;}
int main(int argc,char **argv){@autoreleasepool{
 if(argc!=2)return 2;KIProbeCurrent=KIProbeBundle.new;KIProbeCurrent.path=@(argv[1]);
 Method method=class_getClassMethod(NSBundle.class,@selector(mainBundle));IMP previous=method_setImplementation(method,(IMP)KIProbeMainBundle);
 BOOL reportable=NO;BOOL valid=KIProductionVerifyReportable(&reportable);method_setImplementation(method,previous);
 NSData *data=[NSJSONSerialization dataWithJSONObject:@{@"valid":@(valid),@"reportable":@(reportable)}options:0 error:nil];fwrite(data.bytes,1,data.length,stdout);puts("");return 0;
}}
