#import <UIKit/UIKit.h>
#import <SceneKit/SceneKit.h>
#import <CommonCrypto/CommonDigest.h>
#import "KernalWeaponsR47.m"
#import "KernalCarousel.m"
static NSInteger Calls,Applied,LegacyApply,SaveCalls;static BOOL ApplyFailure;
static BOOL TestUpdateBlocked;
__attribute__((visibility("default"))) BOOL KernalAppUpdateAccessBlocked(void){return TestUpdateBlocked;}
static void Check(BOOL v,const char *why){if(!v){fprintf(stderr,"WEAPONS_FAIL %s\n",why);exit(1);}}
@interface SelectionManager:NSObject { @public NSInteger _selectedWeaponIndex; }
@property(nonatomic)BOOL armaSelected;
@property(nonatomic)NSInteger selectedWeaponIndex;
+(instancetype)shared;
@end
@implementation SelectionManager
+(instancetype)shared{static SelectionManager *m;static dispatch_once_t once;dispatch_once(&once,^{m=self.new;m->_selectedWeaponIndex=1;m.armaSelected=YES;});return m;}
-(NSInteger)selectedWeaponIndex{return _selectedWeaponIndex==2?2:1;}
-(void)setSelectedWeaponIndex:(NSInteger)i{_selectedWeaponIndex=i;}
@end
@interface AssetManager:NSObject
+(instancetype)shared;
-(BOOL)replaceShaderForOption:(NSInteger)i error:(NSError **)e;
@end
@implementation AssetManager
+(instancetype)shared{static AssetManager *m;static dispatch_once_t once;dispatch_once(&once,^{m=self.new;});return m;}
-(BOOL)replaceShaderForOption:(NSInteger)i error:(NSError **)e{Calls++;Applied=i;Check(i>=1&&i<=7,"valid shader option");NSData *d=[NSData dataWithContentsOfFile:[NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:KWResource(i)]];Check(d.length>100000&&!memcmp(d.bytes,"UnityFS",7),"same canonical path and UnityFS resource");if(ApplyFailure){if(e)*e=[NSError errorWithDomain:@"fixture"code:1 userInfo:@{NSLocalizedDescriptionKey:@"fixture failure"}];return NO;}return YES;}
@end
@interface ActionManager:NSObject
+(instancetype)shared;
-(void)performShaderOperationWithCompletion:(void(^)(BOOL,NSString *))completion;
@end
@implementation ActionManager
+(instancetype)shared{static ActionManager *m;static dispatch_once_t once;dispatch_once(&once,^{m=self.new;});return m;}
-(void)performShaderOperationWithCompletion:(void(^)(BOOL,NSString *))completion{LegacyApply++;NSInteger i=SelectionManager.shared.selectedWeaponIndex;BOOL ok=[AssetManager.shared replaceShaderForOption:i error:nil];if(ok)[NSUserDefaults.standardUserDefaults setInteger:i forKey:@"FFAssets510.SelectedShader"];if(completion)completion(ok,nil);}
@end
@interface WeaponsController:UIViewController
@property(nonatomic,getter=isProcessing)BOOL processing;
-(void)updateSelectionUI;
@end
@interface FFAssets34Stage5Navigation:UIView
@property(nonatomic,weak)WeaponsController *owner;
-(void)ffStage5Action:(UIButton *)b;
@end
@implementation FFAssets34Stage5Navigation
-(void)ffStage5Action:(UIButton *)b{if(self.owner.processing)return;SelectionManager *m=SelectionManager.shared;if(b.tag==KW_WEAPON1||b.tag==KW_WEAPON2){m.selectedWeaponIndex=b.tag==KW_WEAPON1?1:2;m.armaSelected=YES;}else if(b.tag==KW_TOGGLE)m.armaSelected=!m.armaSelected;else if(b.tag==KW_SAVE)SaveCalls++;[self.owner updateSelectionUI];}
@end
@implementation WeaponsController
-(void)updateSelectionUI{SelectionManager *m=SelectionManager.shared;((UIButton *)[self.view viewWithTag:KW_WEAPON1]).selected=m.selectedWeaponIndex==1;((UIButton *)[self.view viewWithTag:KW_WEAPON2]).selected=m.selectedWeaponIndex==2;}
@end
static UIButton *Button(UIView *parent,NSInteger tag,FFAssets34Stage5Navigation *nav,UIImage *image){UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom];b.tag=tag;b.frame=CGRectMake(10,10,114,52);[b addTarget:nav action:@selector(ffStage5Action:)forControlEvents:UIControlEventTouchUpInside];if(image)[b setImage:image forState:UIControlStateNormal];[parent addSubview:b];return b;}
@interface WeaponsDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow *window;
@end
@implementation WeaponsDelegate
-(BOOL)application:(UIApplication *)a didFinishLaunchingWithOptions:(NSDictionary *)o{
 [NSUserDefaults.standardUserDefaults removeObjectForKey:@"FFAssets510.SelectedShader"];
 self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];WeaponsController *vc=WeaponsController.new;self.window.rootViewController=vc;[self.window makeKeyAndVisible];vc.view.backgroundColor=UIColor.blackColor;
 FFAssets34Stage5Navigation *nav=[[FFAssets34Stage5Navigation alloc]initWithFrame:CGRectMake(0,0,1,1)];nav.owner=vc;[vc.view addSubview:nav];UIView *panel=[[UIView alloc]initWithFrame:CGRectMake(12,100,vc.view.bounds.size.width-24,430)];[vc.view addSubview:panel];
 UIImage *one=[UIImage imageWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"Weapon1"ofType:@"png"]],*two=[UIImage imageWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"Weapon2"ofType:@"png"]];Check(one&&two,"legacy artwork decoded");Button(panel,KW_WEAPON1,nav,one);Button(panel,KW_WEAPON2,nav,two);UIButton *save=Button(panel,KW_SAVE,nav,nil);[vc updateSelectionUI];
 KWInstall(vc.view,nav,vc);KWCarousel *c=objc_getAssociatedObject(vc.view,KWControlKey);Check(c&&KWNewHooksReady&&c.pages.count==9,"six weapons plus none installed");
 [UIView setAnimationsEnabled:NO];
 for(NSInteger logical=0;logical<KWCount;logical++){NSInteger option=KWOption(logical);
  NSInteger before=Calls;[c choose:logical animated:NO];Check(Calls==before&&SelectionManager.shared.selectedWeaponIndex==option&&SelectionManager.shared.armaSelected,"selection does not apply and new index not clamped");
  __block BOOL called=NO;[ActionManager.shared performShaderOperationWithCompletion:^(BOOL ok,NSString *m){Check(ok,"apply callback success");called=YES;}];Check(called&&Applied==option,"selected shader reaches original AssetManager");Check([NSUserDefaults.standardUserDefaults integerForKey:@"FFAssets510.SelectedShader"]==option,"only successful choice persisted");
 }
 Check(LegacyApply==1,"retained legacy one uses unchanged apply method");
 NSInteger countBefore=Calls;SelectionManager.shared.selectedWeaponIndex=2;SelectionManager.shared.armaSelected=YES;
 [c sync];Check(c.logical==KWCount&&!SelectionManager.shared.armaSelected,"retired runtime selection becomes none");
 [ActionManager.shared performShaderOperationWithCompletion:^(BOOL ok,NSString *m){Check(!ok&&m.length,"retired direct apply is rejected");}];Check(Calls==countBefore,"retired option never reaches engine");
 [NSUserDefaults.standardUserDefaults setInteger:2 forKey:@"FFAssets510.SelectedShader"];SelectionManager *retired=SelectionManager.new;retired.armaSelected=YES;
 Check(retired.selectedWeaponIndex==2&&!retired.armaSelected,"retired persisted selection cleared safely");
 Check([NSUserDefaults.standardUserDefaults integerForKey:@"FFAssets510.SelectedShader"]==2,"old applied receipt kept for restoration");
 [NSUserDefaults.standardUserDefaults setInteger:7 forKey:@"FFAssets510.SelectedShader"];
 [c choose:5 animated:NO];Check(SelectionManager.shared.selectedWeaponIndex==7,"selection recovers from retired state");
 SelectionManager *fresh=SelectionManager.new;Check(fresh.selectedWeaponIndex==7,"last successful new option restored in a new manager");
 [c choose:3 animated:NO];NSInteger saved=[NSUserDefaults.standardUserDefaults integerForKey:@"FFAssets510.SelectedShader"];ApplyFailure=YES;[ActionManager.shared performShaderOperationWithCompletion:^(BOOL ok,NSString *m){Check(!ok&&m.length,"failure callback preserved");}];Check([NSUserDefaults.standardUserDefaults integerForKey:@"FFAssets510.SelectedShader"]==saved,"failed apply does not persist");ApplyFailure=NO;
 [c choose:KWCount animated:NO];Check(!SelectionManager.shared.armaSelected,"none clears only weapon flag");[c accessibilityIncrement];Check(c.logical==0,"none wraps right to first");[c accessibilityDecrement];Check(c.logical==KWCount,"first wraps left to none");
 NSInteger i=SelectionManager.shared.selectedWeaponIndex;vc.processing=YES;[c choose:4 animated:NO];Check(SelectionManager.shared.selectedWeaponIndex==i,"busy guard");vc.processing=NO;save.enabled=NO;[c choose:4 animated:NO];Check(SelectionManager.shared.selectedWeaponIndex==i,"disabled save guard");save.enabled=YES;
 TestUpdateBlocked=YES;NSInteger callCount=Calls;[c choose:4 animated:NO];Check(SelectionManager.shared.selectedWeaponIndex==i,"mandatory update stops selection");[ActionManager.shared performShaderOperationWithCompletion:^(BOOL ok,NSString *message){Check(!ok&&message.length,"mandatory update stops shader apply");}];Check(Calls==callCount,"blocked update touches no resources");TestUpdateBlocked=NO;
 for(NSInteger j=0;j<30;j++)KWInstall(vc.view,nav,vc);Check(objc_getAssociatedObject(vc.view,KWControlKey)==c,"repeated layouts do not duplicate carousel");
 for(NSNumber *width in @[@296,@366,@744]){CGRect f=panel.frame;f.size.width=width.doubleValue;panel.frame=f;KWUpdate(vc.view);Check(CGSizeEqualToSize(c.bounds.size,CGSizeMake(114,52))&&save.bounds.size.height==44,"original sizes retained");}
 // Decode every provided logo and show all five at once for visual inspection.
 [c removeFromSuperview];CGFloat w=vc.view.bounds.size.width;
 for(NSInteger option=3;option<=7;option++){UIImage *im=KWNewImage(option);Check(im.CGImage!=nil,"new logo decoded");UIImageView *v=[[UIImageView alloc]initWithImage:im];v.contentMode=UIViewContentModeScaleAspectFit;v.frame=CGRectMake(18,65+(option-3)*145,w-36,110);[vc.view addSubview:v];UILabel *l=[[UILabel alloc]initWithFrame:CGRectMake(18,175+(option-3)*145,w-36,25)];l.text=KWName(option);l.textColor=UIColor.cyanColor;l.textAlignment=NSTextAlignmentCenter;[vc.view addSubview:l];}
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{UIGraphicsBeginImageContextWithOptions(vc.view.bounds.size,YES,2);[vc.view drawViewHierarchyInRect:vc.view.bounds afterScreenUpdates:YES];[UIImagePNGRepresentation(UIGraphicsGetImageFromCurrentImageContext())writeToFile:[NSHomeDirectory()stringByAppendingPathComponent:@"Documents/weapons-r56.png"]atomically:YES];UIGraphicsEndImageContext();printf("WEAPONS_R56_PASS options=6 retired_blocked=1 stable_ids=1 saved_retired_migrated=1 none=1 selected_only_until_apply=1 legacy_original=1 exact_new_resources=5 failed_apply_not_persisted=1 layouts=30 widths=3 game_file_writes=0\n");fflush(stdout);exit(0);});return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(WeaponsDelegate.class));}}
