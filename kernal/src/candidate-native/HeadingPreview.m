#import <UIKit/UIKit.h>
static void KWUpdate(UIView *host){(void)host;}
#import "KernalDefaults-r17.m"
@interface HeadingPreview : UIResponder<UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation HeadingPreview
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
 self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];UIViewController *vc=UIViewController.new;self.window.rootViewController=vc;[self.window makeKeyAndVisible];vc.view.backgroundColor=UIColor.blackColor;
 CGFloat w=vc.view.bounds.size.width-24;
 UIView *card=[[UIView alloc] initWithFrame:CGRectMake(12,100,w,140)];card.tag=0x46538044;card.backgroundColor=KDBg();card.layer.cornerRadius=14;card.layer.borderWidth=.75;card.layer.borderColor=[UIColor colorWithRed:.10 green:.29 blue:.39 alpha:1].CGColor;[vc.view addSubview:card];
 UIImageView *icon=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chart.bar"]];icon.tintColor=UIColor.cyanColor;icon.frame=CGRectMake(11,9,17,17);[card addSubview:icon];
 UILabel *title=[[UILabel alloc] initWithFrame:CGRectMake(35,9,w-45,18)];title.text=@"ANÁLISIS GENERAL";[card addSubview:title];
 NSArray *names=@[@"HEADSHOT %",@"WIN RATE",@"DAÑO PROMEDIO",@"SUPERVIVENCIA"];
 CGFloat cw=(w-16)/4;NSMutableArray *frames=NSMutableArray.new;
 for(NSUInteger i=0;i<4;i++){
  UIView *cell=[[UIView alloc] initWithFrame:CGRectMake(9+i*cw,32,cw-2,103)];cell.layer.cornerRadius=18;cell.layer.borderWidth=.6;cell.layer.borderColor=[UIColor colorWithRed:.10 green:.29 blue:.39 alpha:1].CGColor;[card addSubview:cell];[frames addObject:[NSValue valueWithCGRect:cell.frame]];
  UILabel *label=[[UILabel alloc] initWithFrame:CGRectMake(0,1,cw-2,19)];label.text=names[i];label.font=[UIFont systemFontOfSize:7];label.textColor=UIColor.lightGrayColor;label.textAlignment=NSTextAlignmentCenter;[cell addSubview:label];
  CGFloat size=MIN(64,cw-10);UIView *ring=[[UIView alloc] initWithFrame:CGRectMake((cw-2-size)/2,23,size,size)];ring.layer.cornerRadius=size/2;ring.layer.borderWidth=4;ring.layer.borderColor=[UIColor colorWithRed:.075 green:.12 blue:.16 alpha:1].CGColor;[cell addSubview:ring];
  UILabel *value=[[UILabel alloc] initWithFrame:ring.bounds];value.text=@"--";value.textColor=UIColor.whiteColor;value.textAlignment=NSTextAlignmentCenter;value.font=[UIFont systemFontOfSize:13];[ring addSubview:value];
 }
 NSUInteger count=card.subviews.count;KDClassificationHeading(vc.view);KDClassificationHeading(vc.view);
 if(card.subviews.count!=count||!icon.hidden||![title.text isEqual:@"DE-CLASIFICATORIA"]||fabs(CGRectGetMidX(title.frame)-w/2)>.1){fprintf(stderr,"HEADING_PREVIEW_FAILED\n");exit(1);}
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.5*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
  UIGraphicsBeginImageContextWithOptions(card.bounds.size,NO,3);[card drawViewHierarchyInRect:card.bounds afterScreenUpdates:YES];UIImage *snapshot=UIGraphicsGetImageFromCurrentImageContext();UIGraphicsEndImageContext();NSString *p=[NSTemporaryDirectory() stringByAppendingPathComponent:@"heading-r17.png"];[UIImagePNGRepresentation(snapshot) writeToFile:p atomically:YES];printf("HEADING_PREVIEW=%s\n",p.UTF8String);fflush(stdout);exit(0);
 });return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(HeadingPreview.class));}}
