#include <unistd.h>
#import <UIKit/UIKit.h>
static void KWUpdate(UIView *host){(void)host;}
#define KR_RANK_FIXTURE 1
#import "KernalDefaults-r26.m"
static void FixtureSync(dispatch_block_t block){dispatch_semaphore_t done=dispatch_semaphore_create(0);dispatch_async(KHQueue(),^{block();dispatch_semaphore_signal(done);});dispatch_semaphore_wait(done,DISPATCH_TIME_FOREVER);}
static void Check(BOOL value,const char *why){if(!value){fprintf(stderr,"R26_FAIL %s\n",why);exit(1);}}
static UILabel *Label(UIView *p,CGRect f,NSString *s,NSInteger tag,CGFloat size){UILabel *v=[[UILabel alloc]initWithFrame:f];v.text=s;v.tag=tag;v.font=[UIFont systemFontOfSize:size];v.textColor=UIColor.lightGrayColor;v.textAlignment=NSTextAlignmentCenter;v.adjustsFontSizeToFitWidth=YES;v.minimumScaleFactor=.55;[p addSubview:v];return v;}
static UIView *Card(UIView *p,CGRect f){UIView *v=[[UIView alloc]initWithFrame:f];v.backgroundColor=KDBg();v.layer.cornerRadius=14;v.layer.borderWidth=.6;v.layer.borderColor=[UIColor colorWithRed:.10 green:.29 blue:.39 alpha:1].CGColor;[p addSubview:v];return v;}
static NSDictionary *Sample(NSTimeInterval stamp){return @{@"gamesplayed":@4,@"wins":@4,@"kills":@33,@"deaths":@9,@"damage":@15859,@"headshotcount":@14,@"hitcount":@240,@"mvpcount":@3,@"triplekills":@3,@"fourkills":@2,@"updatedAt":@((long long)stamp)};}
@interface RotationDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow *window;
@end
@implementation RotationDelegate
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
 UIView *report=Card(vc.view,CGRectMake(12,254,rw,180));report.tag=0x46538045;Label(report,CGRectMake(15,8,rw-30,18),@"REPORTE GENERAL",0x465380F0,11);
 CGFloat bw=(rw-26)/6;NSArray *titles=@[@"PARTIDAS",@"VICTORIAS",@"KILLS",@"K/D PROM.",@"HEADSHOTS %",@"DAÑO / PART."];
 for(NSInteger i=0;i<6;i++){UIView *cell=Card(report,CGRectMake(8+i*(bw+2),31,bw,58));Label(cell,CGRectMake(3,7,bw-6,20),titles[i],0,6.4);Label(cell,CGRectMake(3,31,bw-6,20),@"--",0x46537020+i,13);}
 CGFloat mw=(rw-24)/3;NSArray *meta=@[@"VERSIÓN",@"ESTADO DE CUENTA",@"ACTUALIZACIÓN"];
 for(NSInteger i=0;i<3;i++){UIView *cell=Card(report,CGRectMake(8+i*(mw+4),101,mw,50));Label(cell,CGRectMake(3,4,mw-6,18),meta[i],0,6.5);Label(cell,CGRectMake(6,24,mw-12,23),i?@"--":@"OB55",i==1?0x46537008:i==2?0x465370C0:0x4653700A,8);}

 UIView *curve=Card(vc.view,CGRectMake(12,448,rw,300));
 Label(curve,CGRectMake(12,8,rw-24,24),@"PERFORMANCE CURVE",0,14);
 UIButton *days=[UIButton buttonWithType:UIButtonTypeCustom];days.tag=0x46535055;days.frame=CGRectMake(rw-85,5,74,30);[days setTitle:@"7 días" forState:UIControlStateNormal];days.titleLabel.font=[UIFont systemFontOfSize:11];[curve addSubview:days];
 UIView *plot=[[UIView alloc]initWithFrame:CGRectMake(12,38,rw-24,163)];plot.tag=KD_PLOT;[curve addSubview:plot];
 for(int i=0;i<3;i++){CGFloat mw=(rw-28)/3;UIView *cell=Card(curve,CGRectMake(8+i*(mw+6),208,mw,83));cell.tag=0x4653A020+i;Label(cell,CGRectMake(3,4,mw-6,20),@[@"K/D",@"Headshot %",@"Win Rate"][i],0,9);Label(cell,CGRectMake(4,25,mw-8,25),@"--",KD_CURRENT+i,18);Label(cell,CGRectMake(4,53,mw-8,13),@"--",0x46535080+i,7);UIView *spark=[[UIView alloc]initWithFrame:CGRectMake(5,70,mw-10,8)];spark.tag=0x4653A030+i;[cell addSubview:spark];}
 KHUChart(vc.view,NO,NO);Check([((UILabel *)[vc.view viewWithTag:KD_CURRENT]).text isEqual:@"2.50"],"default curve preserved before readings");
 CALayer *(^root)(void)=^CALayer *{for(CALayer *l in plot.layer.sublayers)if([l.name isEqual:@"kernal.history26.chart"])return l;return nil;};
 NSString *(^heading)(void)=^NSString *{for(CALayer *l in root().sublayers)if([l isKindOfClass:CATextLayer.class])return [(CATextLayer *)l string];return @"";};
 Check([heading()containsString:@"DEMO"]&&plot.subviews.count==0,"original plot vector demo no overlay");
 UIGraphicsBeginImageContextWithOptions(vc.view.bounds.size,NO,2);[vc.view drawViewHierarchyInRect:vc.view.bounds afterScreenUpdates:YES];[UIImagePNGRepresentation(UIGraphicsGetImageFromCurrentImageContext())writeToFile:[NSTemporaryDirectory()stringByAppendingPathComponent:@"curve-r26-default.png"] atomically:YES];UIGraphicsEndImageContext();
 NSUInteger count=vc.view.subviews.count,children=performance.subviews.count,reportChildren=report.subviews.count;
 NSString *uid=@"237724291";[NSUserDefaults.standardUserDefaults setObject:uid forKey:@"FFAssets53.ActiveUID"];
 NSDictionary *cs=Sample(NSDate.date.timeIntervalSince1970-8);
 NSMutableDictionary *modes=NSMutableDictionary.new;
 for(NSInteger i=1;i<=3;i++)modes[@[@"solo",@"duo",@"squad"][i-1]]=@{@"gamesplayed":@(10*i),@"wins":@(2*i),@"kills":@(30*i),@"deaths":@(8*i),@"damage":@(30000*i),@"headshotkills":@(9*i),@"survivaltime":@(6000*i)};
 NSDictionary *br=@{@"modes":modes,@"updatedAt":@((long long)NSDate.date.timeIntervalSince1970-4)};
 NSDictionary *stats=@{@"csRanked":cs,@"brRanked":br,@"accountStatus":@"Sin ban reportado",@"releaseVersion":@"OB55"};
 NSString *owner=KHHash([@"FIXTURE-DEVICE" dataUsingEncoding:NSUTF8StringEncoding]),*license=KHHash([@"FIXTURE-LICENSE-SCOPE" dataUsingEncoding:NSUTF8StringEncoding]);
 KHOwner=owner;KHLicense=license;KHRegion=@"US";
 KDSetProfile(vc.view,uid,@"Fixture",@"US",stats);
 Check([heading()containsString:@"ESTIMACIÓN INICIAL"]&&![heading()containsString:@"DEMO"],"single reading has explicitly labeled initial estimate");
 NSArray *(^bounds)(NSString *)=^NSArray *(NSString *name){NSMutableArray *out=NSMutableArray.new;for(CALayer *l in root().sublayers)if([l.name isEqual:name])[out addObject:[NSValue valueWithCGRect:CGPathGetPathBoundingBox(((CAShapeLayer *)l).path)]];return out;};
 
 for(int series=0;series<3;series++){
  NSDictionary *row=cs;NSArray *v=KHUEstimateValues(row,NO,series,KHUSharedKDMaximum());Check(v.count==9,"nine estimate control values");for(NSNumber *n in v)Check(isfinite(n.doubleValue)&&n.doubleValue>=0&&n.doubleValue<=1,"estimate bounded");
  NSArray *m=KDS26Metrics(row,NO);double expected=series?[m[series==1?0:3]doubleValue]:[KDS26Ratio(row[@"kills"],row[@"deaths"],NO)doubleValue]/KHUSharedKDMaximum();Check(fabs([v.lastObject doubleValue]-expected)<1e-12,"estimate terminates at exact actual statistic");Check([v isEqual:KHUEstimateValues(row,NO,series,KHUSharedKDMaximum())],"deterministic no redraw jitter");
 }
 Check(KHUEstimateValues(@{},NO,0,5).count==0&&KHUEstimateValues(@{},NO,1,5).count==0&&KHUEstimateValues(@{},NO,2,5).count==0,"no estimated missing metric");
 NSMutableDictionary *identical=cs.mutableCopy;identical[@"updatedAt"]=@([cs[@"updatedAt"]longLongValue]+1);Check(KHUInitialEstimate(@[cs,identical],NO),"repeat without changed statistics keeps initial estimate");NSMutableDictionary *changed=identical.mutableCopy;changed[@"kills"]=@34;Check(!KHUInitialEstimate(@[cs,changed],NO),"real change replaces initial estimate");
 NSArray *singleDE=bounds(@"initial-estimate");Check(singleDE.count==3,"three orientative estimate paths");for(NSValue *b in singleDE)Check(b.CGRectValue.size.height>.1,"initial curves are not flat");NSUInteger bases=0,dots=0;for(CALayer *l in root().sublayers){if([l.name isEqual:@"base-demo"])bases++;if([l.name isEqual:@"reading-dot"])dots++;if([l isKindOfClass:CATextLayer.class])Check(![[(CATextLayer *)l string]containsString:@"escalas propias"],"removed legend stays hidden");}Check(bases==0&&dots==3,"no predetermined curve when actual statistics exist");
 KDS26Coordinator *singleState=objc_getAssociatedObject(vc.view,KDS26Key);singleState.br=YES;KDS26Paint(singleState,NO);NSArray *singleBR=bounds(@"initial-estimate");for(int i=0;i<3;i++)Check(!CGRectEqualToRect([singleDE[i]CGRectValue],[singleBR[i]CGRectValue]),"all single-reading guides follow DE/BR actual values");
 NSMutableDictionary *partialStats=stats.mutableCopy,*partialModes=modes.mutableCopy,*missingDuo=[modes[@"duo"]mutableCopy];[missingDuo removeObjectForKey:@"wins"];partialModes[@"duo"]=missingDuo;partialStats[@"brRanked"]=@{@"modes":partialModes,@"updatedAt":br[@"updatedAt"]};singleState.stats=partialStats;KDProfileStats=partialStats;KDS26Paint(singleState,NO);Check([((UILabel *)[vc.view viewWithTag:KD_CURRENT+2]).text isEqual:@"--"]&&CGRectIsNull([bounds(@"initial-estimate")[2]CGRectValue]),"missing BR win has no borrowed demo line");
 singleState.br=NO;singleState.stats=stats;KDProfileStats=stats;KDS26Paint(singleState,NO);
 UIGraphicsBeginImageContextWithOptions(vc.view.bounds.size,NO,2);[vc.view drawViewHierarchyInRect:vc.view.bounds afterScreenUpdates:YES];[UIImagePNGRepresentation(UIGraphicsGetImageFromCurrentImageContext())writeToFile:[NSTemporaryDirectory()stringByAppendingPathComponent:@"curve-r26-single.png"] atomically:YES];UIGraphicsEndImageContext();
  FixtureSync(^{[NSFileManager.defaultManager removeItemAtURL:KHDirectory() error:nil];for(int i=2;i>=0;i--){NSMutableDictionary *st=stats.mutableCopy,*d=cs.mutableCopy,*b=br.mutableCopy;d[@"updatedAt"]=@([cs[@"updatedAt"]longLongValue]-i*60);d[@"kills"]=@(33-i);b[@"updatedAt"]=@([br[@"updatedAt"]longLongValue]-i*60);NSMutableDictionary *historicalModes=NSMutableDictionary.new;for(NSString *key in modes){NSMutableDictionary *entry=[modes[key]mutableCopy];entry[@"kills"]=@([entry[@"kills"]intValue]-i);entry[@"headshotkills"]=@([entry[@"headshotkills"]intValue]-i);entry[@"wins"]=@([entry[@"wins"]intValue]-(i>0?1:0));historicalModes[key]=entry;}b[@"modes"]=historicalModes;st[@"csRanked"]=d;st[@"brRanked"]=b;Check(KHIngest(KHCurrentScope(),@{@"uid":uid,@"name":@"Fixture",@"region":@"US",@"stats":st},NSDate.date.timeIntervalSince1970,YES)!=nil,"chart fixture durable readings");}KHUSnapshot=KHSummary(KHCurrentScope(),uid,@"US");});
 KDSetProfile(vc.view,uid,@"Fixture",@"US",stats);
 Check([heading()hasPrefix:@"DE · HISTORIAL REAL"]&&[heading()containsString:@"DÍA CON DATOS"],"DE actual chart history");Check([((UILabel *)[vc.view viewWithTag:KD_CURRENT]).text isEqual:@"3.67"],"curve current KD connected");Check([((UILabel *)[vc.view viewWithTag:KD_CURRENT+1]).text isEqual:@"5.83%"],"curve head impacts connected");
 
 Check([days.currentTitle isEqual:@"1 día"]&&!days.userInteractionEnabled,"day badge starts at first recorded day");
 NSDictionary *originalSummary=KHUSnapshot;NSMutableDictionary *hundred=KHUSnapshot.mutableCopy;hundred[@"firstSeen"]=@(NSDate.date.timeIntervalSince1970-99*86400-1);hundred[@"savedDayCount"]=@3;KHUSnapshot=hundred;KHUChart(vc.view,NO,NO);Check([days.currentTitle isEqual:@"100 días"]&&[heading()containsString:@"3 DÍAS CON DATOS"],"badge tenure differs from recorded days");KHUSnapshot=originalSummary;KHUChart(vc.view,NO,NO);
 NSArray *historyDE=bounds(@"real-readings");Check(historyDE.count==3&&bounds(@"initial-estimate").count==0&&! [heading()containsString:@"ESTIMACIÓN"],"genuine recorded variation uses only real history");
 KDS26Coordinator *state=objc_getAssociatedObject(vc.view,KDS26Key);Check(state!=nil,"one coordinator");
 NSTimer *timer=state.timer;KDUpdate(vc.view);Check(state.timer==timer,"no duplicate timer");
 Check([((UILabel *)[vc.view viewWithTag:0x4b440120]).text isEqual:@"DE-CLASIFICATORIA"],"initial DE");
 Check([((UILabel *)[vc.view viewWithTag:0x465380F0]).text isEqual:@"REPORTE GENERAL · DE"],"initial report DE");
 Check([((UILabel *)[vc.view viewWithTag:0x46537020]).text isEqual:@"4"],"initial report CS");
 NSDictionary *total=KDS26BRTotal(br);Check([total[@"gamesplayed"] intValue]==60&&[total[@"wins"] intValue]==12,"weighted all modes");
 NSMutableDictionary *partial=[modes mutableCopy],*duo=[partial[@"duo"] mutableCopy];[duo removeObjectForKey:@"wins"];partial[@"duo"]=duo;
 NSDictionary *unknown=KDS26BRTotal(@{@"modes":partial});Check(!unknown[@"wins"]&&[unknown[@"kills"] intValue]==180,"missing played-mode counter not zero");
 for(NSString *mode in @[@"solo",@"duo",@"squad"]){NSMutableDictionary *bad=partial.mutableCopy;[bad removeObjectForKey:mode];Check(!KDS26BRTotal(@{@"modes":bad})[@"gamesplayed"],"no partial total disguised as all modes");}
 // Deterministic boundary, pause, data-read independence and reduced motion.
 [state.timer invalidate];state.wasVisible=NO;state.lastTick=0;state.elapsed=0;
 KDS26Advance(state,100,YES,NO);KDS26Advance(state,104.99,YES,NO);Check(!state.br,"not before five seconds");
 KDS26Advance(state,105,YES,NO);Check(state.br,"switch at five seconds");
 Check([((UILabel *)[vc.view viewWithTag:0x46537042]).text isEqual:@"30.00%"],"BR headshot kills");
 Check([((UILabel *)[vc.view viewWithTag:0x46537046]).text isEqual:@"20.00%"],"BR weighted win");
 Check([((UILabel *)[vc.view viewWithTag:0x4653704A]).text isEqual:@"3000.00"],"BR weighted damage");
 Check([((UILabel *)[vc.view viewWithTag:0x4653704E]).text isEqual:@"10:00"],"BR weighted survival");Check([heading()hasPrefix:@"BR · HISTORIAL REAL"],"BR curve mode synchronized");Check([((UILabel *)[vc.view viewWithTag:KD_CURRENT]).text isEqual:@"3.75"]&&[((UILabel *)[vc.view viewWithTag:KD_CURRENT+2]).text isEqual:@"20.00%"],"BR curve uses actual totals");
 NSArray *expected=@[@"60",@"12",@"180",@"3.75",@"30.00%",@"3000.00"];
 for(NSInteger i=0;i<6;i++)Check([((UILabel *)[vc.view viewWithTag:0x46537020+i]).text isEqual:expected[i]],"synchronized BR report");
 KDS26Advance(state,106,YES,NO);KDS26Advance(state,106,NO,NO);double elapsed=state.elapsed;
 KDS26Advance(state,999,NO,NO);KDS26Advance(state,1000,YES,NO);Check(state.br&&state.elapsed==elapsed,"hidden time excluded");
 KDS26Advance(state,1003.9,YES,NO);Check(state.br,"pause retains remaining time");
 state.reduceMotionOverride=YES;KDS26Advance(state,1004,YES,YES);Check(!state.br&&!state.pending,"reduced motion instant same cadence");
 Check(![((UILabel *)[vc.view viewWithTag:0x4b440120]).layer animationForKey:@"r26.shift"],"no shift reduced motion");Check(![plot.layer animationForKey:@"r26.fade"]&&![[vc.view viewWithTag:KD_CURRENT].layer animationForKey:@"r26.fade"],"curve respects reduced motion");
 // Return to real timer, verify a genuine five-second cycle and screenshot both modes.
 state.reduceMotionOverride=NO;state.elapsed=0;state.lastTick=CACurrentMediaTime();state.wasVisible=YES;state.switches=0;
 __weak KDS26Coordinator *weak=state;
 state.timer=[NSTimer timerWithTimeInterval:.25 repeats:YES block:^(NSTimer *t){KDS26Coordinator *s=weak;if(!s){[t invalidate];return;}KDS26Advance(s,CACurrentMediaTime(),KDS26Visible(performance),YES);}];
 [[NSRunLoop mainRunLoop]addTimer:state.timer forMode:NSRunLoopCommonModes];
 void(^capture)(NSString *)=^(NSString *name){UIGraphicsBeginImageContextWithOptions(vc.view.bounds.size,NO,2);[vc.view drawViewHierarchyInRect:vc.view.bounds afterScreenUpdates:YES];UIImage *im=UIGraphicsGetImageFromCurrentImageContext();UIGraphicsEndImageContext();[UIImagePNGRepresentation(im)writeToFile:[NSTemporaryDirectory()stringByAppendingPathComponent:name] atomically:YES];};
 capture(@"rotation-r26-de.png");state.elapsed=0;state.lastTick=CACurrentMediaTime();
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(4.7*NSEC_PER_SEC)),dispatch_get_main_queue(),^{Check(!state.br&&!state.pending,"real DE remains until boundary");});
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(5.55*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
  Check(state.br&&state.switches==1,"real timer BR after five seconds");NSArray *historyBR=bounds(@"real-readings");for(int i=0;i<3;i++)Check(!CGRectEqualToRect([historyDE[i]CGRectValue],[historyBR[i]CGRectValue]),"real timer changes curve geometry with statistics");
  CAKeyframeAnimation *plotFade=(id)[plot.layer animationForKey:@"r26.fade"],*numberFade=(id)[[vc.view viewWithTag:KD_CURRENT].layer animationForKey:@"r26.fade"];
  Check(plotFade&&numberFade&&plotFade.duration==.60&&numberFade.duration==.60,"actual five-second switch animates curve and numbers");
  Check([plotFade.values[1]doubleValue]<[plotFade.values[0]doubleValue]&&[plotFade.values[2]doubleValue]==[plotFade.values[0]doubleValue],"fade out and in without persistent opacity loss");
  NSUInteger lines=0;for(CALayer *l in root().sublayers){if([l.name isEqual:@"real-readings"]){Check(((CAShapeLayer *)l).lineWidth>=2.4&&CGColorGetAlpha(((CAShapeLayer *)l).strokeColor)==1,"bright actual series");Check([l animationForKey:@"r26.chart"]!=nil,"new curve stroke animates");lines++;}if([l isKindOfClass:CATextLayer.class])Check(![[(CATextLayer *)l string]containsString:@"escalas propias"],"legend still hidden after rotation");}Check(lines==3,"three real series");Check(bounds(@"initial-estimate").count==0,"real rotation never falls back to estimated history");
  
  Check([((UILabel *)[vc.view viewWithTag:0x465380F0]).text isEqual:@"REPORTE GENERAL · BR"],"report header rotates with data");
  capture(@"rotation-r26-br.png");Check([heading()hasPrefix:@"BR ·"],"real timer synchronizes curve");
  Check(vc.view.subviews.count==count&&performance.subviews.count==children&&report.subviews.count==reportChildren,"no views added by animations");
 });
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(10.6*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
  Check(!state.br&&state.switches==2,"second real cycle DE");
  Check([((UILabel *)[vc.view viewWithTag:0x46537020]).text isEqual:@"4"],"CS report restored");
  // A canceled callback must not repaint the old UID or hidden mode.
  KDS26Switch(state,YES);Check(state.pending,"animated transition scheduled");
  [NSUserDefaults.standardUserDefaults setObject:@"2072519031" forKey:@"FFAssets53.ActiveUID"];KDUpdate(vc.view);
  Check(!state.pending&&!state.br&&!state.uid.length,"UID change cancels transition");Check(![plot.layer animationForKey:@"r26.fade"]&&![[vc.view viewWithTag:KD_CURRENT].layer animationForKey:@"r26.fade"],"UID change cancels curve animations");
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.3*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
   Check([((UILabel *)[vc.view viewWithTag:0x46537020]).text isEqual:@"--"],"late animation cannot restore old data");Check([heading()containsString:@"DEMO"]&&[((UILabel *)[vc.view viewWithTag:KD_CURRENT]).text isEqual:@"2.50"],"new UID no other UID curve");
   Check([((UILabel *)[vc.view viewWithTag:0x46537008]).text isEqual:@"--"],"account status independent and UID guarded");
   Check(vc.view.subviews.count==count&&performance.subviews.count==children&&report.subviews.count==reportChildren,"no transient snapshots");
   printf("R26_ROTATION_PASS five_second_real_cycles=2 atomic_report=1 weighted_BR=1 unknown_not_zero=1 pause=1 reduced_motion=1 late_callback_guard=1 original_views_layers=1 previews=%s\n",NSTemporaryDirectory().UTF8String);fflush(stdout);exit(0);
  });
 });return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(RotationDelegate.class));}}
