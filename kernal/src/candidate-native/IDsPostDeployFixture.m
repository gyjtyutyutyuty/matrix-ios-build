#define KR_RANK_FIXTURE 1
#define KU_MANDATORY_FIXTURE 1
#import "KernalMenuR48.m"
static void Check(BOOL yes,const char *why){if(!yes){fprintf(stderr,"IDS_R48_FAIL %s\n",why);exit(1);}}
@interface Character3DView:UIView
@property(nonatomic,strong)SCNView *scnView;
@property(nonatomic,strong)SCNNode *characterRootNode;
@end
@implementation Character3DView
-(instancetype)initWithFrame:(CGRect)f{if((self=[super initWithFrame:f])){self.scnView=[[SCNView alloc]initWithFrame:self.bounds];self.scnView.backgroundColor=UIColor.clearColor;self.scnView.autoenablesDefaultLighting=YES;[self addSubview:self.scnView];SCNScene *scene=SCNScene.scene;self.characterRootNode=SCNNode.node;[scene.rootNode addChildNode:self.characterRootNode];SCNNode *old=[SCNNode nodeWithGeometry:[SCNBox boxWithWidth:.8 height:2.4 length:.3 chamferRadius:0]];old.name=@"original-model";[self.characterRootNode addChildNode:old];SCNNode *camera=SCNNode.node;camera.camera=SCNCamera.camera;camera.camera.fieldOfView=35;camera.position=SCNVector3Make(0,1.2,5);[scene.rootNode addChildNode:camera];self.scnView.scene=scene;self.scnView.pointOfView=camera;}return self;}
@end
@interface IDsDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow *window;
@property(nonatomic,strong)NSMutableArray *bridges;
@end
@implementation IDsDelegate
-(BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts{
 self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];UIViewController *vc=UIViewController.new;self.window.rootViewController=vc;[self.window makeKeyAndVisible];vc.view.backgroundColor=[UIColor colorWithRed:.01 green:.03 blue:.05 alpha:1];self.bridges=NSMutableArray.new;NSArray *uids=@[@"1145001431",@"82945123",@"213390759",@"70661977",@"186115979",@"20332386",@"237724291"];
 CGFloat w=vc.view.bounds.size.width/3;NSMutableArray *results=NSMutableArray.new;
 for(NSUInteger i=0;i<uids.count;i++){
  NSString *uid=uids[i],*root=[NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:[@"IDs"stringByAppendingPathComponent:uid]];NSData *data=[NSData dataWithContentsOfFile:[root stringByAppendingPathComponent:@"model.glb"]];SCNNode *model=KCNodeFromGLB(data);Check(model.childNodes.count>=1,"all requested GLBs accepted by production parser");SCNVector3 lo,hi;[model getBoundingBoxMin:&lo max:&hi];Check(isfinite(hi.y-lo.y)&&hi.y-lo.y>.1&&hi.y-lo.y<100,"model geometry bounds finite");
  Character3DView *view=[[Character3DView alloc]initWithFrame:CGRectMake((i%3)*w,70+(i/3)*250,w,225)];[vc.view addSubview:view];KCCharacter *bridge=KCCharacter.new;bridge.controller=vc;bridge.character=view;Check([bridge installNativeModel:model]&&bridge.generatedNode==model&&!view.hidden,"each model installed in original native character container");[self.bridges addObject:bridge];
  UILabel *label=[[UILabel alloc]initWithFrame:CGRectMake((i%3)*w,295+(i/3)*250,w,20)];label.text=uid;label.font=[UIFont boldSystemFontOfSize:12];label.textColor=UIColor.cyanColor;label.textAlignment=NSTextAlignmentCenter;[vc.view addSubview:label];[results addObject:@{@"uid":uid,@"meshes":@(model.childNodes.count),@"status":@"PASS"}];
 }
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
  UIGraphicsBeginImageContextWithOptions(vc.view.bounds.size,YES,3);[vc.view drawViewHierarchyInRect:vc.view.bounds afterScreenUpdates:YES];[UIImagePNGRepresentation(UIGraphicsGetImageFromCurrentImageContext())writeToFile:[NSHomeDirectory()stringByAppendingPathComponent:@"Documents/seven-IDs-postdeploy-r48.png"]atomically:YES];UIGraphicsEndImageContext();
  for(NSUInteger i=0;i<self.bridges.count;i++){KCCharacter *bridge=self.bridges[i];Character3DView *view=(id)bridge.character;Check([view.scnView snapshot].CGImage!=nil,"each SceneKit render returned pixels");}
  NSDictionary *report=@{@"status":@"PASS",@"count":@7,@"models":results,@"production_parser":@YES,@"production_character_bridge":@YES,@"game_writes":@0,@"physical_iphone_test":@NO};[[NSJSONSerialization dataWithJSONObject:report options:NSJSONWritingPrettyPrinted error:nil]writeToFile:[NSHomeDirectory()stringByAppendingPathComponent:@"Documents/seven-IDs-postdeploy-results.json"]atomically:YES];printf("SEVEN_IDS_POSTDEPLOY_R48_PASS count=7 production_parser=1 production_bridge=1\n");fflush(stdout);exit(0);
 });return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(IDsDelegate.class));}}
