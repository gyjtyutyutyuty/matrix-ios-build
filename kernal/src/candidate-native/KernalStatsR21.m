#import <QuartzCore/QuartzCore.h>
// Only existing Estado labels and progress layers. No replacement view/image.
static const void *KDS21ClockKey=&KDS21ClockKey;
static NSString *KDS21UID;
static NSNumber *KDS21Stamp;
static NSDictionary *KDS21Last,*KDS21Previous;

static NSNumber *KDS21Ratio(id a,id b,BOOL bounded) {
    NSNumber *x=KDCount(a),*y=KDCount(b);
    if(!x||!y||y.doubleValue<=0||(bounded&&x.doubleValue>y.doubleValue))return nil;
    return @(x.doubleValue/y.doubleValue);
}
static NSArray *KDS21Fractions(NSDictionary *cs) {
    NSNumber *a=KDS21Ratio(cs[@"headshotcount"],cs[@"hitcount"],YES);
    NSNumber *b=KDS21Ratio(cs[@"mvpcount"],cs[@"gamesplayed"],YES);
    NSNumber *triple=KDCount(cs[@"triplekills"]),*four=KDCount(cs[@"fourkills"]),*games=KDCount(cs[@"gamesplayed"]);
    // Average of the two per-match percentages, never a sum or headshot-kill ratio.
    NSNumber *c=triple&&four&&games.doubleValue>0?@((triple.doubleValue+four.doubleValue)/(2*games.doubleValue)):nil;
    NSNumber *d=KDS21Ratio(cs[@"wins"],cs[@"gamesplayed"],YES);
    return @[a?:NSNull.null,b?:NSNull.null,c?:NSNull.null,d?:NSNull.null];
}
static NSString *KDS21Percent(id fraction) {
    return [fraction isKindOfClass:NSNumber.class]?[NSString stringWithFormat:@"%.2f%%",[fraction doubleValue]*100]:@"--";
}
static NSString *KDS21Delta(id old,id current,BOOL percent) {
    if(![old isKindOfClass:NSNumber.class]||![current isKindOfClass:NSNumber.class])return @"--";
    double n=([current doubleValue]-[old doubleValue])*(percent?100:1);
    if(fabs(n)<.005)n=0;
    return [NSString stringWithFormat:percent?@"%+.2f pp":@"%+.2f",n];
}
static void KDS21Ring(UIView *host,NSInteger index,id fraction) {
    UIView *drawing=[host viewWithTag:0x46537041+index*4];
    NSArray *layers=drawing.layer.sublayers;
    if(layers.count!=2||![layers[1] isKindOfClass:CAShapeLayer.class])return;
    CAShapeLayer *progress=layers[1];
    [progress removeAnimationForKey:@"ff52.strokeEnd"];[progress removeAnimationForKey:@"ff52.strokeColor"];
    [CATransaction begin];[CATransaction setDisableActions:YES];
    progress.strokeEnd=[fraction isKindOfClass:NSNumber.class]?MIN(1,MAX(0,[fraction doubleValue])):0;
    UIColor *color=index==3?[UIColor colorWithRed:1 green:.74 blue:0 alpha:1]:KDColor(index);
    progress.strokeColor=color.CGColor;progress.lineCap=kCALineCapRound;
    [CATransaction commit];
}
static NSString *KDS21Elapsed(id stamp,NSTimeInterval now) {
    NSNumber *n=KDCount(stamp);
    if(!n||n.doubleValue<1577836800||n.doubleValue>now+30)return @"--";
    unsigned long long seconds=(unsigned long long)MAX(0,floor(now-n.doubleValue));
    unsigned long long days=seconds/86400;seconds%=86400;
    NSString *clock=[NSString stringWithFormat:@"%02llu:%02llu:%02llu",seconds/3600,(seconds/60)%60,seconds%60];
    return days?[NSString stringWithFormat:@"%llud %@",days,clock]:clock;
}
static BOOL KDS21Visible(UIView *view) {
    if(!view.window||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return NO;
    for(UIView *v=view;v;v=v.superview)if(v.hidden||v.alpha<=.01)return NO;
    return YES;
}
static void KDS21Tick(UIView *host) {
    UILabel *label=(UILabel *)[host viewWithTag:0x465370C0];if(![label isKindOfClass:UILabel.class])return;
    NSString *active=[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"];
    NSDictionary *cs=[KDProfileUID isEqualToString:active]&&[KDProfileStats[@"csRanked"] isKindOfClass:NSDictionary.class]?KDProfileStats[@"csRanked"]:@{};
    label.text=KDS21Elapsed(cs[@"updatedAt"],NSDate.date.timeIntervalSince1970);
    label.numberOfLines=1;label.adjustsFontSizeToFitWidth=YES;label.minimumScaleFactor=.55;
    label.accessibilityLabel=@"Tiempo desde la última actualización de estadísticas DE";
    label.accessibilityValue=label.text;
}
@interface KDS21Clock:NSObject
@property(nonatomic,weak)UIView *host;
@property(nonatomic,strong)NSTimer *timer;
@end
@implementation KDS21Clock
- (void)dealloc {[_timer invalidate];}
@end
static void KDS21StartClock(UIView *host) {
    if(![host viewWithTag:0x465370C0])return;
    KDS21Tick(host);
    KDS21Clock *clock=objc_getAssociatedObject(host,KDS21ClockKey);
    if(clock)return;
    clock=KDS21Clock.new;clock.host=host;__weak KDS21Clock *weak=clock;
    clock.timer=[NSTimer timerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer){
        KDS21Clock *strong=weak;if(!strong||!strong.host){[timer invalidate];return;}
        UILabel *label=(UILabel *)[strong.host viewWithTag:0x465370C0];
        if(KDS21Visible(label))KDS21Tick(strong.host);
    }];
    [[NSRunLoop mainRunLoop] addTimer:clock.timer forMode:NSRunLoopCommonModes];
    objc_setAssociatedObject(host,KDS21ClockKey,clock,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void KDS21Update(UIView *host,NSDictionary *stats) {
    UIView *card=[host viewWithTag:0x46538044];
    for(UIView *view in card.subviews)if([view isKindOfClass:UILabel.class]) {
        UILabel *label=(UILabel *)view;
        if([label.text isEqualToString:@"WIN RATE"])label.text=@"MVP";
        else if([label.text isEqualToString:@"DAÑO PROMEDIO"])label.text=@"TRC";
        else if([label.text isEqualToString:@"SUPERVIVENCIA"])label.text=@"WIN";
    }
    NSDictionary *cs=[stats[@"csRanked"] isKindOfClass:NSDictionary.class]?stats[@"csRanked"]:@{};
    NSArray *fractions=KDS21Fractions(cs);
    for(NSInteger i=0;i<4;i++) {
        KDSetExistingLabel(host,0x46537042+i*4,KDS21Percent(fractions[i]));KDS21Ring(host,i,fractions[i]);
        UILabel *value=(id)[host viewWithTag:0x46537042+i*4];
        if([value isKindOfClass:UILabel.class]){value.adjustsFontSizeToFitWidth=YES;value.minimumScaleFactor=.55;}
    }
    NSNumber *damagePerGame=KDS21Ratio(cs[@"damage"],cs[@"gamesplayed"],NO),*kd=KDS21Ratio(cs[@"kills"],cs[@"deaths"],NO);
    NSArray *report=@[KDStatCount(cs[@"gamesplayed"]),KDStatCount(cs[@"wins"]),KDStatCount(cs[@"kills"]),
        kd?[NSString stringWithFormat:@"%.2f",kd.doubleValue]:@"--",KDS21Percent(fractions[0]),
        damagePerGame?[NSString stringWithFormat:@"%.2f",damagePerGame.doubleValue]:@"--"];
    for(NSInteger i=0;i<6;i++)KDSetExistingLabel(host,0x46537020+i,report[i]);
    UILabel *status=(UILabel *)[host viewWithTag:0x46537008];
    if([status isKindOfClass:UILabel.class]) {
        NSString *value=stats[@"accountStatus"];
        BOOL safe=[value isEqual:@"Sin ban reportado"],ban=[value isEqual:@"Ban reportado"];
        status.text=safe?@"SAFE":ban?@"BAN":@"--";
        status.textColor=safe?KDColor(1):ban?[UIColor colorWithRed:1 green:.16 blue:.22 alpha:1]:UIColor.secondaryLabelColor;
    }
    NSString *uid=stats?KDProfileUID:nil;NSNumber *stamp=KDCount(cs[@"updatedAt"]);
    if(![uid isEqual:KDS21UID]){KDS21UID=uid.copy;KDS21Stamp=nil;KDS21Last=nil;KDS21Previous=nil;}
    if(stamp&&(!KDS21Stamp||stamp.doubleValue>KDS21Stamp.doubleValue)) {
        KDS21Previous=KDS21Last;KDS21Last=cs.copy;KDS21Stamp=stamp;
    }
    NSArray *old=KDS21Fractions(KDS21Previous?:@{});
    for(NSInteger i=0;i<4;i++)KDSetExistingLabel(host,0x46538020+i,KDS21Delta(old[i],fractions[i],YES));
    id previousKD=KDS21Ratio(KDS21Previous[@"kills"],KDS21Previous[@"deaths"],NO);
    KDSetExistingLabel(host,0x465370B0,KDS21Delta(old[3],fractions[3],YES));
    KDSetExistingLabel(host,0x465370B1,KDS21Delta(previousKD,kd,NO));
    KDSetExistingLabel(host,0x465370B2,KDS21Delta(old[0],fractions[0],YES));
    KDSetExistingLabel(host,0x46538024,KDS21Delta(previousKD,kd,NO));
    if(stamp)KDSetExistingLabel(host,0x465370D0,@"");
    KDS21StartClock(host);
}
