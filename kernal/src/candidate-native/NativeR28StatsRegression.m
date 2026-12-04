#include <unistd.h>
#import <UIKit/UIKit.h>
static void KWUpdate(UIView *host){(void)host;}
#define KR_RANK_FIXTURE 1
#import "KernalDefaults-r28.m"
static void FixtureSync(dispatch_block_t block){dispatch_semaphore_t done=dispatch_semaphore_create(0);dispatch_async(KHQueue(),^{block();dispatch_semaphore_signal(done);});dispatch_semaphore_wait(done,DISPATCH_TIME_FOREVER);}
static void Check(BOOL value,const char *why){if(!value){fprintf(stderr,"R28_FAIL %s\n",why);exit(1);}}
static UILabel *Label(UIView *p,CGRect f,NSString *s,NSInteger tag,CGFloat size){UILabel *v=[[UILabel alloc]initWithFrame:f];v.text=s;v.tag=tag;v.font=[UIFont systemFontOfSize:size];v.textColor=UIColor.lightGrayColor;v.textAlignment=NSTextAlignmentCenter;v.adjustsFontSizeToFitWidth=YES;v.minimumScaleFactor=.55;[p addSubview:v];return v;}
static UIView *Card(UIView *p,CGRect f){UIView *v=[[UIView alloc]initWithFrame:f];v.backgroundColor=KDBg();v.layer.cornerRadius=14;v.layer.borderWidth=.6;v.layer.borderColor=[UIColor colorWithRed:.10 green:.29 blue:.39 alpha:1].CGColor;[p addSubview:v];return v;}
static NSDictionary *Sample(NSTimeInterval stamp){return @{@"gamesplayed":@4,@"wins":@4,@"kills":@33,@"deaths":@9,@"damage":@15859,@"headshotcount":@14,@"hitcount":@240,@"mvpcount":@3,@"triplekills":@3,@"fourkills":@2,@"updatedAt":@((long long)stamp)};}
@interface StatsDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow *window;
@end
@implementation StatsDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
 self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];UIViewController *vc=UIViewController.new;self.window.rootViewController=vc;[self.window makeKeyAndVisible];vc.view.backgroundColor=UIColor.blackColor;
 Label(vc.view,CGRectMake(20,45,240,30),@"KERNAL · Estado",0,22);
 CGFloat w=vc.view.bounds.size.width,rw=w-24,cw=(rw-16)/4;
 UIView *performance=Card(vc.view,CGRectMake(12,100,rw,140));performance.tag=0x46538044;
 Label(performance,CGRectMake(35,9,rw-45,18),@"ANÁLISIS GENERAL",0,11);
 NSArray *names=@[@"HEADSHOT %",@"WIN RATE",@"DAÑO PROMEDIO",@"SUPERVIVENCIA"];
 for(NSInteger i=0;i<4;i++){
  Card(performance,CGRectMake(9+i*cw,32,cw-2,103));Label(performance,CGRectMake(8+i*cw,33,cw,19),names[i],0,7);
  CGFloat size=MIN(64,cw-10);UIView *ring=[[UIView alloc]initWithFrame:CGRectMake(8+i*cw+(cw-size)/2,55,size,size)];ring.tag=0x46537040+i*4;[performance addSubview:ring];
  UIView *drawing=[[UIView alloc]initWithFrame:ring.bounds];drawing.tag=ring.tag+1;[ring addSubview:drawing];
  for(int j=0;j<2;j++){CAShapeLayer *layer=CAShapeLayer.layer;layer.path=[UIBezierPath bezierPathWithArcCenter:CGPointMake(size/2,size/2) radius:size/2-4 startAngle:-M_PI_2 endAngle:M_PI*1.5 clockwise:YES].CGPath;layer.strokeColor=(j?KDColor(i):[UIColor colorWithRed:.065 green:.11 blue:.15 alpha:1]).CGColor;layer.fillColor=UIColor.clearColor.CGColor;layer.lineWidth=4;layer.strokeEnd=j?0:1;[drawing.layer addSublayer:layer];}
  Label(ring,CGRectMake(7,size*.34,size-14,size*.32),@"--",ring.tag+2,13);
  Label(performance,CGRectMake(8+i*cw,123,cw,11),@"--",0x46538020+i,6.2);
 }
 UIView *report=Card(vc.view,CGRectMake(12,254,rw,180));Label(report,CGRectMake(15,8,rw-30,18),@"REPORTE GENERAL",0,11);
 CGFloat bw=(rw-26)/6;NSArray *titles=@[@"PARTIDAS",@"VICTORIAS",@"KILLS",@"K/D PROM.",@"HEADSHOTS %",@"DAÑO / PART."];
 for(NSInteger i=0;i<6;i++){UIView *cell=Card(report,CGRectMake(8+i*(bw+2),31,bw,58));Label(cell,CGRectMake(3,7,bw-6,20),titles[i],0,6.4);Label(cell,CGRectMake(3,31,bw-6,20),@"--",0x46537020+i,13);}
 CGFloat mw=(rw-24)/3;NSArray *meta=@[@"VERSIÓN",@"ESTADO DE CUENTA",@"ACTUALIZACIÓN"];
 for(NSInteger i=0;i<3;i++){UIView *cell=Card(report,CGRectMake(8+i*(mw+4),101,mw,50));Label(cell,CGRectMake(3,4,mw-6,18),meta[i],0,6.5);Label(cell,CGRectMake(6,24,mw-12,23),i?@"--":@"OB55",i==1?0x46537008:i==2?0x465370C0:0x4653700A,8);}
 NSUInteger count=vc.view.subviews.count,childCount=performance.subviews.count,reportCount=report.subviews.count;
 NSString *uid=@"237724291";[NSUserDefaults.standardUserDefaults setObject:uid forKey:@"FFAssets53.ActiveUID"];
 NSDictionary *sample=Sample(NSDate.date.timeIntervalSince1970-5);
 KDSetProfile(vc.view,uid,@"Fixture",@"US",@{@"csRanked":sample,@"accountStatus":@"Sin ban reportado",@"releaseVersion":@"OB55"});
 NSArray *expected=@[@"5.83%",@"75.00%",@"62.50%",@"100.00%"];
 for(NSInteger i=0;i<4;i++){Check([((UILabel *)[vc.view viewWithTag:0x46537042+i*4]).text isEqual:expected[i]],"CS percentages");CAShapeLayer *progress=(id)((UIView *)[vc.view viewWithTag:0x46537041+i*4]).layer.sublayers[1];Check(fabs(progress.strokeEnd-[KDS28Fractions(sample)[i] doubleValue])<.001,"original progress layer");}
 NSArray *values=@[@"4",@"4",@"33",@"3.67",@"5.83%",@"3964.75"];
 for(NSInteger i=0;i<6;i++)Check([((UILabel *)[vc.view viewWithTag:0x46537020+i]).text isEqual:values[i]],"report values");
 Check(vc.view.subviews.count==count&&performance.subviews.count==childCount&&report.subviews.count==reportCount,"no covering views");
 Check([((UILabel *)[vc.view viewWithTag:0x46537008]).text isEqual:@"SAFE"],"explicit safe");
 Check([KDS28Elapsed(@(1792500000),1792503661) isEqual:@"01:01:01"]&&[KDS28Elapsed(@(1792500000),1792590061) isEqual:@"1d 01:01:01"],"elapsed clock");
 Check([KDS28Elapsed(@YES,1792500000) isEqual:@"--"]&&[KDS28Elapsed(@(1792500400),1792500000) isEqual:@"--"],"bad/future timestamp");
 for(id bad in @[@YES,@-1,@1.2,@"4",NSNull.null]){NSMutableDictionary *cs=sample.mutableCopy;cs[@"mvpcount"]=bad;Check(KDS28Fractions(cs)[1]==NSNull.null,"invalid counters not accepted");}
 NSDictionary *zero=@{@"gamesplayed":@0,@"wins":@0,@"kills":@0,@"headshotcount":@0,@"hitcount":@0,@"triplekills":@0,@"fourkills":@0,@"mvpcount":@0};
 for(id v in KDS28Fractions(zero))Check(v==NSNull.null,"zero denominator not invented");
 KDS28Update(vc.view,@{@"csRanked":sample,@"accountStatus":@"Ban reportado"});UILabel *ban=(id)[vc.view viewWithTag:0x46537008];CGFloat r,g,b,a;[ban.textColor getRed:&r green:&g blue:&b alpha:&a];Check([ban.text isEqual:@"BAN"]&&r>.9&&g<.4,"BAN red");
 KDS28Update(vc.view,@{@"csRanked":sample});Check([ban.text isEqual:@"SIN VERIFICAR"],"unknown ban never safe");
 KDSetProfile(vc.view,uid,@"Fixture",@"US",@{@"csRanked":sample,@"accountStatus":@"Sin ban reportado",@"releaseVersion":@"OB55"});
 UILabel *clock=(id)[vc.view viewWithTag:0x465370C0];NSString *first=clock.text;NSNumber *stamp=sample[@"updatedAt"];
 KDUpdate(vc.view);Check([KDProfileStats[@"csRanked"][@"updatedAt"] isEqual:stamp],"redraw never refreshes source timestamp");
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(2.2*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
  Check(![clock.text isEqual:first]&&![clock.text isEqual:@"--"],"clock advances on original label");
  UIGraphicsBeginImageContextWithOptions(vc.view.bounds.size,NO,2);[vc.view drawViewHierarchyInRect:vc.view.bounds afterScreenUpdates:YES];UIImage *image=UIGraphicsGetImageFromCurrentImageContext();UIGraphicsEndImageContext();NSString *path=[NSTemporaryDirectory() stringByAppendingPathComponent:@"stats-r28-preview.png"];[UIImagePNGRepresentation(image) writeToFile:path atomically:YES];
  [NSUserDefaults.standardUserDefaults setObject:@"2072519031" forKey:@"FFAssets53.ActiveUID"];KDUpdate(vc.view);Check([clock.text isEqual:@"--"],"UID switch clears clock");
  for(NSInteger i=0;i<4;i++)Check([((UILabel *)[vc.view viewWithTag:0x46537042+i*4]).text isEqual:@"--"],"UID switch clears stats");
  printf("R28_STATS_PASS impact=5.83 mvp=75 trc=62.5 win=100 original_layers=1 original_views=1 ban_colours=1 unknown_not_safe=1 live_clock=1 UID_guard=1 preview=%s\n",path.UTF8String);fflush(stdout);exit(0);
 });return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(StatsDelegate.class));}}
