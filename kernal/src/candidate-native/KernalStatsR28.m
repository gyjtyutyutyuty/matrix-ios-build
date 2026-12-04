#import <QuartzCore/QuartzCore.h>
// R22 owns only the existing Estado text and progress layers. No snapshots/views.
static const void *KDS28Key=&KDS28Key;
static NSNumber *KDS28Ratio(id a,id b,BOOL bounded) {
    NSNumber *x=KDCount(a),*y=KDCount(b);
    if(!x||!y||y.doubleValue<=0||(bounded&&x.doubleValue>y.doubleValue))return nil;
    return @(x.doubleValue/y.doubleValue);
}
static NSArray *KDS28Fractions(NSDictionary *cs) {
    NSNumber *a=KDS28Ratio(cs[@"headshotcount"],cs[@"hitcount"],YES);
    NSNumber *b=KDS28Ratio(cs[@"mvpcount"],cs[@"gamesplayed"],YES);
    NSNumber *triple=KDCount(cs[@"triplekills"]),*four=KDCount(cs[@"fourkills"]),*games=KDCount(cs[@"gamesplayed"]);
    NSNumber *c=triple&&four&&games.doubleValue>0?@((triple.doubleValue+four.doubleValue)/(2*games.doubleValue)):nil;
    NSNumber *d=KDS28Ratio(cs[@"wins"],cs[@"gamesplayed"],YES);
    return @[a?:NSNull.null,b?:NSNull.null,c?:NSNull.null,d?:NSNull.null];
}
static NSDictionary *KDS28BRTotal(NSDictionary *source) {
    NSDictionary *modes=[source[@"modes"] isKindOfClass:NSDictionary.class]?source[@"modes"]:@{};
    NSMutableDictionary *out=NSMutableDictionary.new;
    for(NSString *field in @[@"gamesplayed",@"wins",@"kills",@"deaths",@"damage",@"headshotkills",@"survivaltime"]) {
        double total=0;BOOL complete=YES;
        for(NSString *mode in @[@"solo",@"duo",@"squad"]) {
            NSDictionary *row=[modes[mode] isKindOfClass:NSDictionary.class]?modes[mode]:@{};
            NSNumber *games=KDCount(row[@"gamesplayed"]),*number=KDCount(row[field]);
            if(!games){complete=NO;break;}
            // Explicit zero played games prove zero contribution; omitted
            // counters for a mode with games remain unknown.
            if(!number&&games.doubleValue==0)continue;
            if(!number){complete=NO;break;}
            total+=number.doubleValue;if(total>2000000000){complete=NO;break;}
        }
        if(complete)out[field]=@((long long)total);
    }
    NSNumber *stamp=KDCount(source[@"updatedAt"]);if(stamp)out[@"updatedAt"]=stamp;
    return out;
}
static NSDictionary *KDS28Row(NSDictionary *stats,BOOL br) {
    NSString *key=br?@"brRanked":@"csRanked";
    NSDictionary *row=[stats[key] isKindOfClass:NSDictionary.class]?stats[key]:@{};
    return br?KDS28BRTotal(row):row;
}
static NSArray *KDS28Metrics(NSDictionary *row,BOOL br) {
    if(!br)return KDS28Fractions(row);
    return @[KDS28Ratio(row[@"headshotkills"],row[@"kills"],YES)?:NSNull.null,
             KDS28Ratio(row[@"wins"],row[@"gamesplayed"],YES)?:NSNull.null,
             KDS28Ratio(row[@"damage"],row[@"gamesplayed"],NO)?:NSNull.null,
             KDS28Ratio(row[@"survivaltime"],row[@"gamesplayed"],NO)?:NSNull.null];
}
static NSString *KDS28Percent(id n) {return [n isKindOfClass:NSNumber.class]?[NSString stringWithFormat:@"%.2f%%",[n doubleValue]*100]:@"--";}
static NSString *KDS28Number(id n) {return [n isKindOfClass:NSNumber.class]?[NSString stringWithFormat:@"%.2f",[n doubleValue]]:@"--";}
static NSString *KDS28Duration(id n) {
    if(![n isKindOfClass:NSNumber.class])return @"--";
    unsigned long long seconds=(unsigned long long)floor([n doubleValue]);
    return [NSString stringWithFormat:@"%llu:%02llu",seconds/60,seconds%60];
}
static NSString *KDS28Delta(id old,id now,BOOL percent) {
    if(![old isKindOfClass:NSNumber.class]||![now isKindOfClass:NSNumber.class])return @"--";
    double n=([now doubleValue]-[old doubleValue])*(percent?100:1);if(fabs(n)<.005)n=0;
    return [NSString stringWithFormat:percent?@"%+.2f pp":@"%+.2f",n];
}
static NSString *KDS28Elapsed(id stamp,NSTimeInterval now) {
    NSNumber *n=KDCount(stamp);if(!n||n.doubleValue<1577836800||n.doubleValue>now+30)return @"--";
    unsigned long long sec=(unsigned long long)MAX(0,floor(now-n.doubleValue)),days=sec/86400;sec%=86400;
    NSString *clock=[NSString stringWithFormat:@"%02llu:%02llu:%02llu",sec/3600,(sec/60)%60,sec%60];
    return days?[NSString stringWithFormat:@"%llud %@",days,clock]:clock;
}
static BOOL KDS28Visible(UIView *view) {
    if(!view||!view.window||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return NO;
    for(UIView *v=view;v;v=v.superview)if(v.hidden||v.alpha<=.01)return NO;
    return YES;
}
static NSArray<UILabel *> *KDS28Titles(UIView *host) {
    UIView *card=[host viewWithTag:0x46538044];NSMutableArray *result=NSMutableArray.new;
    for(NSInteger i=0;i<4;i++) {
        UILabel *label=(id)[card viewWithTag:0x4b440230+i];
        if([label isKindOfClass:UILabel.class])[result addObject:label];
    }
    if(result.count==4)return result;
    [result removeAllObjects];
    for(UIView *view in card.subviews)if([view isKindOfClass:UILabel.class]&&view.frame.origin.y>=30&&view.frame.origin.y<55&&view.tag==0)[result addObject:view];
    [result sortUsingComparator:^NSComparisonResult(UIView *a,UIView *b){return a.frame.origin.x<b.frame.origin.x?NSOrderedAscending:a.frame.origin.x>b.frame.origin.x?NSOrderedDescending:NSOrderedSame;}];
    if(result.count!=4)return @[];
    for(NSInteger i=0;i<4;i++)((UIView *)result[i]).tag=0x4b440230+i;
    return result;
}
static UILabel *KDS28ReportHead(UIView *root) {
    UILabel *tagged=(id)[root viewWithTag:0x4b440222];if([tagged isKindOfClass:UILabel.class])return tagged;
    for(UIView *child in root.subviews) {
        if([child isKindOfClass:UILabel.class]&&[((UILabel *)child).text isEqualToString:@"HEADSHOTS %"]){child.tag=0x4b440222;return (id)child;}
        UILabel *found=KDS28ReportHead(child);if(found)return found;
    }
    return nil;
}
@interface KDS28Coordinator:NSObject
@property(nonatomic,weak)UIView *host;
@property(nonatomic,strong)NSTimer *timer;
@property(nonatomic,strong)id backgroundObserver;
@property(nonatomic,copy)NSString *uid;
@property(nonatomic)BOOL br,pending,nextBR,wasVisible,reduceMotionOverride;
@property(nonatomic)NSUInteger generation,switches;
@property(nonatomic)CFTimeInterval lastTick;
@property(nonatomic)NSTimeInterval elapsed;
@property(nonatomic,strong)NSMutableDictionary *lastRows,*previousRows;
@property(nonatomic,copy)NSDictionary *stats;
@property(nonatomic,strong)NSArray *ringTargets;
@end
static void KDS28Paint(KDS28Coordinator *state,BOOL animateRings);
static NSArray<UILabel *> *KDS28Labels(UIView *host) {
    NSMutableArray *labels=[KDS28Titles(host) mutableCopy];
    NSMutableArray *tags=[@[@(0x4b440120),@(0x465380F0),@(0x465370B0),@(0x465370B1),@(0x465370B2),@(0x46538024)] mutableCopy];
    for(NSInteger i=0;i<4;i++){[tags addObject:@(0x46537042+i*4)];[tags addObject:@(0x46538020+i)];}
    for(NSInteger i=0;i<6;i++)[tags addObject:@(0x46537020+i)];
    for(NSNumber *tag in tags){UILabel *label=(id)[host viewWithTag:tag.integerValue];if([label isKindOfClass:UILabel.class])[labels addObject:label];}
    UILabel *head=KDS28ReportHead([host viewWithTag:0x46538045]);if(head)[labels addObject:head];
    // Include the ORIGINAL Performance Curve numbers, deltas and headings.
    for(NSInteger i=0;i<3;i++){
        for(NSNumber *tag in @[@(KD_CURRENT+i),@(0x46535080+i)]){UILabel *v=(id)[host viewWithTag:tag.integerValue];if([v isKindOfClass:UILabel.class])[labels addObject:v];}
        for(UIView *v in [host viewWithTag:0x4653A020+i].subviews)if([v isKindOfClass:UILabel.class]&&v.tag==0&&v.frame.origin.y<30)[labels addObject:v];
    }
    return labels;
}
static NSArray<CALayer *> *KDS28TransitionLayers(UIView *host){
    NSMutableArray *layers=NSMutableArray.new;for(UILabel *v in KDS28Labels(host))[layers addObject:v.layer];
    for(NSNumber *tag in @[@(KD_PLOT),@(0x4653A030),@(0x4653A031),@(0x4653A032)]){UIView *v=[host viewWithTag:tag.integerValue];if(v)[layers addObject:v.layer];}
    return layers;
}
static void KDS28Cancel(KDS28Coordinator *state,BOOL commitPending) {
    state.generation++;if(commitPending&&state.pending)state.br=state.nextBR;state.pending=NO;
    for(CALayer *layer in KDS28TransitionLayers(state.host)){[layer removeAnimationForKey:@"r28.fade"];[layer removeAnimationForKey:@"r28.shift"];}
    for(CALayer *root in [state.host viewWithTag:KD_PLOT].layer.sublayers)for(CALayer *line in root.sublayers)[line removeAnimationForKey:@"r28.chart"];
    for(NSInteger i=0;i<4;i++)[[state.host viewWithTag:0x46537041+i*4].layer.sublayers.lastObject removeAnimationForKey:@"r28.stroke"];
}
@implementation KDS28Coordinator
- (void)dealloc {[_timer invalidate];if(_backgroundObserver)[NSNotificationCenter.defaultCenter removeObserver:_backgroundObserver];}
@end
static void KDS28Ring(KDS28Coordinator *state,NSInteger i,id value,BOOL animate) {
    UIView *drawing=[state.host viewWithTag:0x46537041+i*4];NSArray *layers=drawing.layer.sublayers;
    if(layers.count!=2||![layers[1] isKindOfClass:CAShapeLayer.class])return;
    CAShapeLayer *progress=layers[1];
    [progress removeAnimationForKey:@"ff52.strokeEnd"];[progress removeAnimationForKey:@"ff52.strokeColor"];
    double target=[value isKindOfClass:NSNumber.class]?MIN(1,MAX(0,[value doubleValue])):0;
    double old=progress.presentationLayer?((CAShapeLayer *)progress.presentationLayer).strokeEnd:progress.strokeEnd;
    UIColor *color=i==3?[UIColor colorWithRed:1 green:.74 blue:0 alpha:1]:KDColor(i);
    [CATransaction begin];[CATransaction setDisableActions:YES];progress.strokeEnd=target;progress.strokeColor=color.CGColor;progress.lineCap=kCALineCapRound;[CATransaction commit];
    BOOL changed=state.ringTargets.count!=4||![state.ringTargets[i] isEqual:value];
    if(animate&&changed&&fabs(old-target)>.0001) {
        CABasicAnimation *a=[CABasicAnimation animationWithKeyPath:@"strokeEnd"];a.fromValue=@(old);a.toValue=@(target);a.duration=.44;
        a.timingFunction=[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];[progress addAnimation:a forKey:@"r28.stroke"];
    } else if(state.reduceMotionOverride||UIAccessibilityIsReduceMotionEnabled())[progress removeAnimationForKey:@"r28.stroke"];
}
static NSDictionary *KDS28ActiveStats(KDS28Coordinator *state) {
    NSString *uid=[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"];
    return state.uid.length&&[KDProfileUID isEqualToString:uid]&&[state.uid isEqualToString:uid]?state.stats:@{};
}
static void KDS28Clock(KDS28Coordinator *state) {
    KHUAgeTick(state.host);
    UILabel *clock=(id)[state.host viewWithTag:0x465370C0];if(![clock isKindOfClass:UILabel.class])return;
    NSDictionary *row=KDS28Row(KDS28ActiveStats(state),state.br);
    NSDictionary *stats=KDS28ActiveStats(state);BOOL cached=[stats[state.br?@"brRankedCached":@"csRankedCached"]isEqual:@YES];
    NSString *age=KDS28Elapsed(row[@"updatedAt"],NSDate.date.timeIntervalSince1970);
    clock.text=KDCount(row[@"updatedAt"])?(cached?[@"Guardado · "stringByAppendingString:age]:age):[stats[@"refreshState"]isEqual:@"updating"]?@"Actualizando…":@"Sin datos del proveedor";
    clock.numberOfLines=1;clock.adjustsFontSizeToFitWidth=YES;clock.minimumScaleFactor=.55;
    clock.accessibilityLabel=state.br?@"Tiempo desde la última actualización BR clasificatoria":@"Tiempo desde la última actualización DE clasificatoria";
    clock.accessibilityValue=clock.text;
}
static void KDS28Paint(KDS28Coordinator *state,BOOL animateRings) {
    UIView *host=state.host;if(!host)return;
    NSDictionary *stats=KDS28ActiveStats(state),*row=KDS28Row(stats,state.br);
    NSArray *metrics=KDS28Metrics(row,state.br);
    NSArray *titles=state.br?@[@"HEADSHOT KILLS %",@"WIN",@"DAÑO PROMEDIO",@"SUPERVIVENCIA"]:@[@"HEADSHOT %",@"MVP",@"TRC",@"WIN"];
    NSArray *labels=KDS28Titles(host);for(NSUInteger i=0;i<labels.count;i++){UILabel *v=labels[i];v.text=titles[i];v.adjustsFontSizeToFitWidth=YES;v.minimumScaleFactor=.55;}
    KDSetExistingLabel(host,0x4b440120,state.br?@"BR-CLASIFICATORIA":@"DE-CLASIFICATORIA");
    KDSetExistingLabel(host,0x465380F0,state.br?@"REPORTE GENERAL · BR":@"REPORTE GENERAL · DE");
    UILabel *head=KDS28ReportHead([host viewWithTag:0x46538045]);head.text=state.br?@"HEADSHOT KILLS %":@"HEADSHOTS %";
    NSMutableArray *rings=metrics.mutableCopy;
    for(NSInteger i=0;i<4;i++) {
        NSString *text=state.br&&i>=2?(i==2?KDS28Number(metrics[i]):KDS28Duration(metrics[i])):KDS28Percent(metrics[i]);
        if(state.br&&i>=2&&[metrics[i] isKindOfClass:NSNumber.class]) {
            // Reuse the template's existing saturating visual scales. The
            // displayed damage/seconds remain raw units, never percentages.
            double n=[metrics[i] doubleValue];rings[i]=@(n/(n+(i==2?500:600)));
        }
        KDSetExistingLabel(host,0x46537042+i*4,text);
        UILabel *value=(id)[host viewWithTag:0x46537042+i*4];
        if([value isKindOfClass:UILabel.class]){value.adjustsFontSizeToFitWidth=YES;value.minimumScaleFactor=.55;}
        KDS28Ring(state,i,rings[i],animateRings);
    }
    state.ringTargets=rings.copy;
    NSNumber *kd=KDS28Ratio(row[@"kills"],row[@"deaths"],NO),*damage=KDS28Ratio(row[@"damage"],row[@"gamesplayed"],NO);
    NSArray *report=@[KDStatCount(row[@"gamesplayed"]),KDStatCount(row[@"wins"]),KDStatCount(row[@"kills"]),KDS28Number(kd),KDS28Percent(metrics[0]),KDS28Number(damage)];
    for(NSInteger i=0;i<6;i++)KDSetExistingLabel(host,0x46537020+i,report[i]);
    UILabel *status=(id)[host viewWithTag:0x46537008];if([status isKindOfClass:UILabel.class]) {
        BOOL safe=[stats[@"accountStatus"] isEqual:@"Sin ban reportado"],ban=[stats[@"accountStatus"] isEqual:@"Ban reportado"];
        BOOL cached=[stats[@"accountStatusCached"]isEqual:@YES];
        status.text=safe?(cached?@"SAFE · guardado":@"SAFE"):ban?(cached?@"BAN · guardado":@"BAN"):(state.uid.length&&stats.count?@"SIN VERIFICAR":@"--");
        status.numberOfLines=2;status.adjustsFontSizeToFitWidth=YES;status.minimumScaleFactor=.55;
        status.accessibilityLabel=@"Estado de cuenta";status.accessibilityValue=status.text;status.textColor=safe?KDColor(1):ban?[UIColor colorWithRed:1 green:.16 blue:.22 alpha:1]:UIColor.secondaryLabelColor;
    }
    NSDictionary *previous=KHUPrevious(state.br?@"BR":@"DE",row)?:state.previousRows[state.br?@"BR":@"DE"]?:@{};NSArray *old=KDS28Metrics(previous,state.br);
    for(NSInteger i=0;i<4;i++)KDSetExistingLabel(host,0x46538020+i,KDS28Delta(old[i],metrics[i],!state.br||i<2));
    id previousKD=KDS28Ratio(previous[@"kills"],previous[@"deaths"],NO);NSInteger win=state.br?1:3;
    KDSetExistingLabel(host,0x465370B0,KDS28Delta(old[win],metrics[win],YES));KDSetExistingLabel(host,0x465370B1,KDS28Delta(previousKD,kd,NO));
    KDSetExistingLabel(host,0x465370B2,KDS28Delta(old[0],metrics[0],YES));KDSetExistingLabel(host,0x46538024,KDS28Delta(previousKD,kd,NO));
    if(KDCount(row[@"updatedAt"]))KDSetExistingLabel(host,0x465370D0,@"");
    KDS28Clock(state);KHUChart(host,state.br,animateRings);KHUStorageStatus(host);
}
static void KDS28Switch(KDS28Coordinator *state,BOOL animate) {
    if(state.pending)return;
    state.nextBR=!state.br;state.switches++;
    if(!animate||state.reduceMotionOverride||UIAccessibilityIsReduceMotionEnabled()) {state.br=state.nextBR;KDS28Paint(state,NO);return;}
    state.pending=YES;NSUInteger epoch=++state.generation;
    for(CALayer *layer in KDS28TransitionLayers(state.host)) {
        CAKeyframeAnimation *fade=[CAKeyframeAnimation animationWithKeyPath:@"opacity"];fade.values=@[@(layer.opacity),@(layer.opacity*.10),@(layer.opacity)];fade.keyTimes=@[@0,@.333,@1];fade.duration=.60;
        fade.timingFunctions=@[[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut],[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut]];
        [layer addAnimation:fade forKey:@"r28.fade"];
        CAKeyframeAnimation *shift=[CAKeyframeAnimation animationWithKeyPath:@"transform.translation.y"];shift.values=@[@0,@-2,@0];shift.keyTimes=fade.keyTimes;shift.duration=.60;shift.additive=YES;shift.timingFunctions=fade.timingFunctions;
        [layer addAnimation:shift forKey:@"r28.shift"];
    }
    __weak KDS28Coordinator *weak=state;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.20*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        KDS28Coordinator *s=weak;if(!s||s.generation!=epoch||!s.pending)return;
        s.br=s.nextBR;s.pending=NO;
        KDS28Paint(s,KHUModeVisible(s.host)&&s.uid.length);
    });
}
static void KDS28Advance(KDS28Coordinator *state,CFTimeInterval now,BOOL visible,BOOL animate) {
    if(!visible||!state.uid.length) {
        if(state.wasVisible||state.pending){KDS28Cancel(state,YES);KDS28Paint(state,NO);}
        state.wasVisible=NO;state.lastTick=0;return;
    }
    if(state.wasVisible&&state.lastTick>0&&now>=state.lastTick)state.elapsed+=now-state.lastTick;
    state.wasVisible=YES;state.lastTick=now;
    if(state.elapsed>=5&&!state.pending) {state.elapsed=fmod(state.elapsed,5);KDS28Switch(state,animate);}
    KDS28Clock(state);
}
static void KDS28Update(UIView *host,NSDictionary *stats) {
    if(![host viewWithTag:0x46538044]&&![host viewWithTag:KD_PLOT])return;
    KDS28Coordinator *state=objc_getAssociatedObject(host,KDS28Key);
    if(!state) {
        state=KDS28Coordinator.new;state.host=host;state.lastRows=NSMutableDictionary.new;state.previousRows=NSMutableDictionary.new;
        objc_setAssociatedObject(host,KDS28Key,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak KDS28Coordinator *weak=state;
        state.backgroundObserver=[NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note){
            KDS28Coordinator *s=weak;if(s){KDS28Cancel(s,YES);s.wasVisible=NO;s.lastTick=0;KDS28Paint(s,NO);}
        }];
        state.timer=[NSTimer timerWithTimeInterval:.25 repeats:YES block:^(NSTimer *timer){
            KDS28Coordinator *s=weak;if(!s||!s.host){[timer invalidate];return;}
            KDS28Advance(s,CACurrentMediaTime(),KHUModeVisible(s.host),YES);
        }];
        [[NSRunLoop mainRunLoop] addTimer:state.timer forMode:NSRunLoopCommonModes];
    }
    NSString *uid=stats?KDProfileUID:nil;
    state.stats=stats?:@{};
    if(![state.uid isEqual:uid]) {
        KDS28Cancel(state,NO);state.uid=uid.copy;state.br=NO;state.elapsed=0;state.lastTick=0;state.wasVisible=NO;
        [state.lastRows removeAllObjects];[state.previousRows removeAllObjects];state.ringTargets=nil;
    }
    for(NSInteger i=0;i<2;i++) {
        NSString *mode=i?@"BR":@"DE";NSDictionary *row=KDS28Row(stats,i==1);NSNumber *stamp=KDCount(row[@"updatedAt"]);
        NSNumber *last=KDCount(state.lastRows[mode][@"updatedAt"]);
        if(stamp&&(!last||stamp.doubleValue>last.doubleValue)) {
            if(state.lastRows[mode])state.previousRows[mode]=state.lastRows[mode];state.lastRows[mode]=row.copy;
        }
    }
    KDS28Paint(state,NO);
    KDS28Advance(state,CACurrentMediaTime(),KHUModeVisible(host),YES);
}
