#define KR_RANK_FIXTURE 1
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
static void KWUpdate(UIView *v){(void)v;}
#import "KernalDefaults-r28.m"
#import "KernalGLB-r28.m"
#import "KernalRememberR20.m"
#import "KernalCharacter-r28.m"
#import "KernalRecargasR29.m"
static void Check(BOOL v,const char *s){if(!v){fprintf(stderr,"R29_RECARGA_FAIL %s\n",s);exit(1);}}
@interface RecargaNav:UIView
@end
@implementation RecargaNav
-(void)ffStage2Select:(UIButton*)sender{
 if(sender!=[self viewWithTag:sender.tag])return;
 for(UIButton *b in self.subviews)if([b isKindOfClass:UIButton.class])b.selected=b==sender;
 [[self.superview viewWithTag:0x4653B000]removeFromSuperview];
 if(sender.tag==0x46535013||sender.tag==0x46535014){UIView *m=[[UIView alloc]initWithFrame:CGRectMake(0,110,self.superview.bounds.size.width,self.superview.bounds.size.height-210)];m.tag=0x4653B000;[self.superview addSubview:m];}
}
@end
@interface FixtureDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow *window;
@end
@implementation FixtureDelegate
-(BOOL)application:(UIApplication*)app didFinishLaunchingWithOptions:(NSDictionary*)options{
 self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];UIViewController *vc=UIViewController.new;self.window.rootViewController=vc;[self.window makeKeyAndVisible];vc.view.backgroundColor=UIColor.blackColor;
 UIView *anchor=[[UIView alloc]initWithFrame:CGRectMake(0,110,vc.view.bounds.size.width,vc.view.bounds.size.height-210)];anchor.tag=0x46535001;[vc.view addSubview:anchor];
 UILabel *heading=[[UILabel alloc]initWithFrame:CGRectMake(20,55,300,40)];heading.text=@"KERNAL       iOS";heading.textColor=UIColor.whiteColor;heading.font=[UIFont systemFontOfSize:27 weight:UIFontWeightBold];[vc.view addSubview:heading];
 RecargaNav *nav=[[RecargaNav alloc]initWithFrame:CGRectMake(0,vc.view.bounds.size.height-95,vc.view.bounds.size.width,80)];[vc.view addSubview:nav];
 NSArray *names=@[@"Basic Aim",@"Spotify",@"Estado",@"HOLO IA VIP",@"AIM IA VIP"];
 for(int i=0;i<5;i++){UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];b.tag=0x46535010+i;b.frame=CGRectMake(i*nav.bounds.size.width/5,0,nav.bounds.size.width/5,60);[b setTitle:names[i]forState:UIControlStateNormal];b.titleLabel.font=[UIFont systemFontOfSize:11 weight:UIFontWeightBold];[nav addSubview:b];}
 KAInstall(vc,nav);UIButton *tab=(UIButton*)[nav viewWithTag:0x46535013];Check([[tab titleForState:0]isEqual:@"RECARGA"],"tab renamed");
 [nav ffStage2Select:tab];KARecharge *c=objc_getAssociatedObject(vc.view,KAKey);Check(c.active&&c.panel&&!c.panel.hidden&&![vc.view viewWithTag:0x4653B000],"maintenance replaced only on Recarga");
 [nav ffStage2Select:(UIButton*)[nav viewWithTag:0x46535014]];Check(c.panel.hidden&&[vc.view viewWithTag:0x4653B000],"other VIP retains maintenance");
 [nav ffStage2Select:tab];Check(!c.panel.hidden,"return to Recarga");
 NSString *html=[NSString stringWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"storefront"ofType:@"html"]encoding:NSUTF8StringEncoding error:nil];
 NSString *css=[NSString stringWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"storefront"ofType:@"css"]encoding:NSUTF8StringEncoding error:nil];
 NSString *js=[NSString stringWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"storefront-app"ofType:@"js"]encoding:NSUTF8StringEncoding error:nil];
 [NSUserDefaults.standardUserDefaults setObject:@"237724291"forKey:@"FFAssets53.ActiveUID"];
 KDProfileUID=@"237724291";KDProfileName=@"PINOL";KDProfileRegion=@"US";KDProfileStats=@{@"level":@99};
 UIGraphicsBeginImageContextWithOptions(CGSizeMake(80,80),NO,1);[UIColor.systemCyanColor setFill];UIRectFill(CGRectMake(0,0,80,80));UIImage *avatar=UIGraphicsGetImageFromCurrentImageContext();UIGraphicsEndImageContext();
 UIImage *banner=[UIImage imageWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"banner"ofType:@"png"]];
 KDProfileImages=[@{@"AVATAR":avatar,@"BANNER":banner?:avatar}mutableCopy];
 NSString *mock=@"window.fetch=async function(path,options){if(options&&options.method==='POST')throw Error('Fixture rejects all writes');const data=path==='/v1/me'?{code:'KR-ABCDEFG23',balance_cents:5000,linked:true,configured:true,sales_enabled:false}:path==='/v1/catalog'?{products:[{id:1,name:'Free Fire · 100 Diamantes',type:'recharge',price_cents:150,required_fields:['player_id'],field_options:{},categories:[{slug:'fps',name:'FPS',sort_order:1}]},{id:2,name:'Pin digital · Ejemplo',type:'pin',price_cents:300,required_fields:[],field_options:{},categories:[]}]}:{orders:[]};return new Response(JSON.stringify(data),{status:200});};";
 html=[html stringByReplacingOccurrencesOfString:@"<link rel=\"stylesheet\" href=\"/app.css\">"withString:[NSString stringWithFormat:@"<style>%@</style>",css]];
 html=[html stringByReplacingOccurrencesOfString:@"<script src=\"/app.js\" defer></script>"withString:@""];
 html=[html stringByReplacingOccurrencesOfString:@"</body>"withString:[NSString stringWithFormat:@"<script>%@%@</script></body>",[[NSString stringWithFormat:@"window.kernalAccount=%@;",KAAccountJSON()]stringByAppendingString:mock],js]];
 WKWebViewConfiguration *cfg=WKWebViewConfiguration.new;cfg.websiteDataStore=WKWebsiteDataStore.nonPersistentDataStore;
 WKWebView *web=[[WKWebView alloc]initWithFrame:c.panel.bounds configuration:cfg];[c.panel addSubview:web];c.web=web;
 [web loadHTMLString:html baseURL:KAOrigin()];
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC),dispatch_get_main_queue(),^{
  [web evaluateJavaScript:@"document.getElementById('balance').textContent+'|'+document.querySelectorAll('.product').length+'|'+document.getElementById('clientCode').textContent+'|'+document.getElementById('accountName').textContent+'|'+document.getElementById('accountAvatar').hidden"completionHandler:^(id result,NSError *error){
   Check(!error&&[result isEqual:@"50.00|2|KR-ABCDEFG23|PINOL|false"],"storefront mock balance catalog code loaded");
   UIGraphicsBeginImageContextWithOptions(vc.view.bounds.size,YES,2);[vc.view drawViewHierarchyInRect:vc.view.bounds afterScreenUpdates:YES];UIImage *shot=UIGraphicsGetImageFromCurrentImageContext();UIGraphicsEndImageContext();
   NSString *p=[NSTemporaryDirectory()stringByAppendingPathComponent:@"r29-recarga.png"];[UIImagePNGRepresentation(shot)writeToFile:p atomically:YES];
   KALogout(vc.view);Check(!c.active&&c.panel.hidden&&c.web==nil,"logout destroys shop session");
   printf("R29_RECARGA_PASS tab=renamed maintenance=replaced other_tabs=preserved catalog=2 account_avatar_banner=1 wallet=fixture logout=cleared no_supplier_calls=1 preview=%s\n",p.UTF8String);fflush(stdout);exit(0);
  }];
 });return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(FixtureDelegate.class));}}
