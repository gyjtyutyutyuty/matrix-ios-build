#define KR_RANK_FIXTURE 1
#import <UIKit/UIKit.h>
#import <SceneKit/SceneKit.h>
static void KWUpdate(UIView *v){(void)v;}
#import "KernalDefaults-r27.m"
#import "KernalGLB-r27.m"
static void Check(BOOL yes,const char *what){if(!yes){fprintf(stderr,"R27_FAIL %s\n",what);exit(1);}}
static NSData *Resource(NSString *name,NSString *ext){return [NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:name ofType:ext]];}
@interface ModelDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow *window;
@end
@implementation ModelDelegate
-(BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
 self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];UIViewController *vc=UIViewController.new;self.window.rootViewController=vc;[self.window makeKeyAndVisible];vc.view.backgroundColor=UIColor.blackColor;
 NSData *raw=Resource(@"reported-before",@"glb");SCNNode *root=KCNodeFromGLB(raw);Check(root.childNodes.count==8,"reported mesh parsed");
 SCNVector3 lo,hi;[root.childNodes[0]getBoundingBoxMin:&lo max:&hi];
 Check(lo.y>.85&&hi.y<.98&&lo.z>-.05&&hi.z<.07,"original reported head repaired at neck rather than leg");
 [root getBoundingBoxMin:&lo max:&hi];Check(hi.z-lo.z<.25&&hi.y-lo.y<1.1,"no detached geometry distorts model bounds");
 // Compare every other decoded position against the source GLB byte for byte.
 const uint8_t *bytes=raw.bytes;NSUInteger n=KGU32(bytes+12);NSDictionary *doc=[NSJSONSerialization JSONObjectWithData:[raw subdataWithRange:NSMakeRange(20,n)]options:0 error:nil];
 NSArray *accessors=doc[@"accessors"],*views=doc[@"bufferViews"],*meshes=doc[@"meshes"];
 for(NSUInteger i=1;i<meshes.count;i++){
  NSDictionary *a=accessors[[meshes[i][@"primitives"][0][@"attributes"][@"POSITION"]unsignedIntegerValue]],*v=views[[a[@"bufferView"]unsignedIntegerValue]];
  NSData *expected=[raw subdataWithRange:NSMakeRange(28+n+[v[@"byteOffset"]unsignedIntegerValue],[v[@"byteLength"]unsignedIntegerValue])];
  SCNGeometrySource *source=[root.childNodes[i].geometry geometrySourcesForSemantic:SCNGeometrySourceSemanticVertex].firstObject;
  Check([expected isEqual:source.data],"other outfit positions unchanged");
 }
 SCNNode *corrected=KCNodeFromGLB(Resource(@"reported-corrected",@"glb"));[corrected.childNodes[0]getBoundingBoxMin:&lo max:&hi];Check(lo.y>.85&&hi.y<.98,"already corrected geometry not rotated twice");
 SCNNode *other=KCNodeFromGLB(Resource(@"uid-741287673",@"glb"));Check(other.childNodes.count==8,"741287673 live output accepted by native reader");
 SCNNode *current=KCNodeFromGLB(Resource(@"uid-2920495797",@"glb"));Check(current.childNodes.count==8,"2920495797 current outfit accepted");
 SCNView *view=[[SCNView alloc]initWithFrame:CGRectMake(10,30,vc.view.bounds.size.width-20,520)];view.backgroundColor=UIColor.blackColor;SCNScene *scene=SCNScene.scene;[scene.rootNode addChildNode:root];
 SCNNode *camera=SCNNode.node;camera.camera=SCNCamera.camera;camera.camera.usesOrthographicProjection=YES;camera.camera.orthographicScale=.56;camera.position=SCNVector3Make(0,.50,3);[scene.rootNode addChildNode:camera];view.scene=scene;view.pointOfView=camera;[vc.view addSubview:view];
 UIImage *banner=[UIImage imageWithData:Resource(@"banner",@"png")];Check(banner!=nil,"source banner decoded");
 UIImage *render=KDBannerForCard(banner,CGSizeMake(360,84),3);Check(CGImageGetWidth(render.CGImage)==1080&&CGImageGetHeight(render.CGImage)==252,"banner rendered at screen pixel density");
 Check(CGImageGetWidth(banner.CGImage)==112,"original miniature preserved without pretending new detail");
 UIImageView *card=[[UIImageView alloc]initWithFrame:CGRectMake(10,570,360,84)];card.image=render;card.layer.cornerRadius=15;card.clipsToBounds=YES;[vc.view addSubview:card];
 UILabel *label=[[UILabel alloc]initWithFrame:CGRectMake(20,20,320,40)];label.text=@"Cuenta · banner original";label.font=[UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];label.textColor=UIColor.whiteColor;[card addSubview:label];
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
  UIGraphicsBeginImageContextWithOptions(vc.view.bounds.size,YES,2);[vc.view drawViewHierarchyInRect:vc.view.bounds afterScreenUpdates:YES];UIImage *shot=UIGraphicsGetImageFromCurrentImageContext();UIGraphicsEndImageContext();
  NSString *p=[NSTemporaryDirectory()stringByAppendingPathComponent:@"r27-model-banner.png"];[UIImagePNGRepresentation(shot)writeToFile:p atomically:YES];
  printf("R27_MODEL_PASS reported_head=attached other_meshes=unchanged corrected_input=no_double_rotation ID741287673=accepted ID2920495797=accepted banner_density=3x source_detail=112 screenshot=%s\n",p.UTF8String);fflush(stdout);exit(0);
 });return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(ModelDelegate.class));}}
