#import <UIKit/UIKit.h>
static void KWUpdate(UIView *host) {(void)host;}
#import "KernalDefaults-r15.m"
@interface PreviewDelegate : UIResponder<UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation PreviewDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
 self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];UIViewController *vc=UIViewController.new;self.window.rootViewController=vc;[self.window makeKeyAndVisible];vc.view.backgroundColor=UIColor.blackColor;
 CGFloat w=vc.view.bounds.size.width-24,rw=w,split=rw*.65;
 UIView *card=[[UIView alloc] initWithFrame:CGRectMake(12,100,w,94)];card.backgroundColor=KDBg();card.layer.cornerRadius=16;card.layer.borderWidth=.75;card.layer.borderColor=[UIColor colorWithRed:.08 green:.23 blue:.30 alpha:1].CGColor;[vc.view addSubview:card];
 UIImageView *avatar=[[UIImageView alloc] initWithFrame:CGRectMake(10,10,56,66)];avatar.tag=0x46535400;avatar.contentMode=UIViewContentModeScaleAspectFit;avatar.layer.cornerRadius=9;avatar.layer.borderWidth=.6;avatar.layer.borderColor=UIColor.systemRedColor.CGColor;[card addSubview:avatar];
 UIView *placeholder=UIView.new;placeholder.tag=0x46535401;[card addSubview:placeholder];
 void(^label)(UIView *,CGRect,NSString *,CGFloat,NSInteger)=^(UIView *p,CGRect f,NSString *text,CGFloat font,NSInteger tag){UILabel *l=[[UILabel alloc] initWithFrame:f];l.text=text;l.font=[UIFont systemFontOfSize:font];l.textColor=UIColor.whiteColor;l.tag=tag;l.numberOfLines=2;[p addSubview:l];};
 label(card,CGRectMake(76,9,split-84,23),@"P I N O L ᴺᵛᴸ100",16,0x46537001);
 label(card,CGRectMake(76,34,24,15),@"UID",7,0);label(card,CGRectMake(103,34,split-111,15),@"",9,0x46537000);
 label(card,CGRectMake(76,56,36,18),@"🛡 Lv.",8,0);label(card,CGRectMake(114,56,34,18),@"",10,0x46537002);
 UIImageView *likes=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"hand.thumbsup"]];likes.tintColor=UIColor.cyanColor;likes.frame=CGRectMake(153,57,13,16);[card addSubview:likes];label(card,CGRectMake(170,56,split-178,18),@"",10,0x46537003);
 label(card,CGRectMake(10,78,56,11),@"",7,0x46537004);
 UIView *clan=[[UIView alloc] initWithFrame:CGRectMake(split,9,rw-split-9,76)];clan.backgroundColor=KDBg();clan.layer.cornerRadius=9;clan.layer.borderWidth=.6;clan.layer.borderColor=[UIColor colorWithRed:.08 green:.23 blue:.30 alpha:1].CGColor;[card addSubview:clan];
 label(clan,CGRectMake(7,7,rw-split-23,18),@"👥  CLAN",8,0);label(clan,CGRectMake(7,29,rw-split-23,18),@"",11,0x46537005);label(clan,CGRectMake(7,49,rw-split-23,23),@"",7,0x46537009);
 NSString *uid=@"237724291";[NSUserDefaults.standardUserDefaults setObject:uid forKey:@"FFAssets53.ActiveUID"];
 KDSetProfile(vc.view,uid,@"P I N O L ᴺᵛᴸ100",@"US",@{@"liked":@193936,@"level":@99,@"clanName":@"P i n o l e r o s X",@"clanLevel":@7,@"memberNum":@54,@"capacity":@55});
 for(NSString *slot in @[@"AVATAR",@"BANNER"]){UIImage *image=[UIImage imageWithContentsOfFile:[NSBundle.mainBundle pathForResource:[@"account-" stringByAppendingString:slot.lowercaseString] ofType:@"png"]];if(!image){fprintf(stderr,"REAL_ART_MISSING\n");exit(1);}KDSetProfileImage(vc.view,uid,slot,image);}
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.5*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
  UIGraphicsBeginImageContextWithOptions(card.bounds.size,NO,3);[card drawViewHierarchyInRect:card.bounds afterScreenUpdates:YES];UIImage *image=UIGraphicsGetImageFromCurrentImageContext();UIGraphicsEndImageContext();
  NSString *p=[NSTemporaryDirectory() stringByAppendingPathComponent:@"profile-r15-real-art.png"];[UIImagePNGRepresentation(image) writeToFile:p atomically:YES];printf("PREVIEW=%s\n",p.UTF8String);fflush(stdout);exit(0);
 });return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(PreviewDelegate.class));}}
