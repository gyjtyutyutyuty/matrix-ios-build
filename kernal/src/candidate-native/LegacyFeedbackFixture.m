#define KR_RANK_FIXTURE 1
#define KU_MANDATORY_FIXTURE 1
#import "KernalMenuR48.m"
static void Check(BOOL value,const char *why){if(!value){fprintf(stderr,"LEGACY_R48_FAIL %s\n",why);exit(1);}}
static void Card(UIView *host,NSString *text){[[host viewWithTag:0x46539010]removeFromSuperview];UIView *card=[[UIView alloc]initWithFrame:CGRectMake(15,200,320,56)];card.tag=0x46539010;UILabel *l=[[UILabel alloc]initWithFrame:card.bounds];l.text=text;[card addSubview:l];[host addSubview:card];}
@interface FFAssets34Stage5Navigation:UIView
-(void)ffStage5Action:(id)sender;
-(void)ff53Poll:(id)sender;
@end
@implementation FFAssets34Stage5Navigation
-(void)ffStage5Action:(id)sender{Card(self.superview,@"SINCRONIZANDO DATOS");}
-(void)ff53Poll:(id)sender{Card(self.superview,@"No pudimos actualizar los datos.");}
@end
@interface LegacyDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow *window;
@end
@implementation LegacyDelegate
-(BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts{
 self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];UIViewController *vc=UIViewController.new;self.window.rootViewController=vc;[self.window makeKeyAndVisible];UIView *host=vc.view;host.backgroundColor=UIColor.blackColor;
 FFAssets34Stage5Navigation *nav=FFAssets34Stage5Navigation.new;[host addSubview:nav];KDInstall(host,nav);
 [nav ffStage5Action:nil];Check(![host viewWithTag:0x46539010],"sync banner removed before action returns");
 [nav ff53Poll:nil];Check(![host viewWithTag:0x46539010],"old failure and retry banner removed before poll returns");
 for(NSString *t in @[@"sincronizando datos...",@"SINCRONIZANDO DATOS…",@"No pudimos actualizar los datos",@"ACTUALIZACIÓN COMPLETA"]){Card(host,t);KDUpdate(host);Check(![host viewWithTag:0x46539010],"legacy variants retired");}
 for(NSString *t in @[@"No se pudo guardar",@"GUARDADO",@"Player ID: 5–15 dígitos",@"Espera a que termine la operación"]){Card(host,t);KDUpdate(host);Check([host viewWithTag:0x46539010]!=nil,"non-sync operation feedback retained");}
 [[host viewWithTag:0x46539010]removeFromSuperview];UILabel *current=UILabel.new;current.text=@"Perfil o modelo no disponible; personaje anterior conservado";[host addSubview:current];KDUpdate(host);Check(current.superview==host&&current.text.length>0,"current character error remains visible");
 UIButton *save=UIButton.new;save.tag=0x46535024;save.hidden=NO;save.enabled=NO;[save setTitle:@"..."forState:UIControlStateNormal];[host addSubview:save];Card(host,@"No pudimos actualizar los datos.");KDUpdate(host);Check(!save.enabled&&[save.currentTitle isEqual:@"..."],"no side effects on Save state");
 UIImage *logo=KWNewImage(7);Check(logo.CGImage!=nil&&CGImageGetAlphaInfo(logo.CGImage)!=kCGImageAlphaNone,"Sangre uses transparent PNG");
 UIImageView *v=[[UIImageView alloc]initWithImage:logo];v.contentMode=UIViewContentModeScaleAspectFit;v.frame=CGRectMake(15,100,host.bounds.size.width-30,180);[host addSubview:v];
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{UIGraphicsBeginImageContextWithOptions(host.bounds.size,YES,2);[host drawViewHierarchyInRect:host.bounds afterScreenUpdates:YES];[UIImagePNGRepresentation(UIGraphicsGetImageFromCurrentImageContext())writeToFile:[NSHomeDirectory()stringByAppendingPathComponent:@"Documents/r48-clean-sangre.png"]atomically:YES];UIGraphicsEndImageContext();printf("LEGACY_R48_PASS sync_hidden=1 old_failure_retry_hidden=1 operation_messages_retained=1 current_character_errors_retained=1 save_state_unchanged=1 sangre_alpha=1 network_calls=0\n");fflush(stdout);exit(0);});return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(LegacyDelegate.class));}}
