static NSDictionary *KHUSnapshot;
static NSString *KHURequest;
static BOOL KHUStorageFailed;
static NSUInteger KHULoadGeneration;
// -1 follows Estado; 0=DE only; 1=BR only.
static NSInteger KHUCurveMode=-1;
static BOOL KHUMatches(void){return [KHUSnapshot[@"scope"]isEqual:KHCurrentScope()]&&[KHUSnapshot[@"uid"]isEqual:KDProfileUID]&&[KHUSnapshot[@"region"]isEqual:KDProfileRegion]&&[KDProfileUID isEqual:[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"]];}
static NSDictionary *KHUPrevious(NSString *mode,NSDictionary *current){
    if(!KHUMatches())return nil;NSDictionary *last=KHUSnapshot[@"last"][mode],*previous=KHUSnapshot[@"previous"][mode];
    double stamp=[current[@"updatedAt"]doubleValue],lastStamp=[last[@"updatedAt"]doubleValue];
    NSDictionary *raw=stamp==lastStamp?previous:stamp>lastStamp?last:nil;
    return [mode isEqual:@"BR"]?KDS24BRTotal(raw?:@{}):raw;
}
static void KHUAccept(NSDictionary *summary,UIView *host){
    if(!summary||![summary[@"scope"]isEqual:KHCurrentScope()]||![summary[@"uid"]isEqual:[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"]]||![summary[@"region"]isEqual:KHRegion])return;
    KHUSnapshot=summary;KDUpdate(host);
}
static void KHURefresh(UIView *host,NSString *uid,NSString *region){
    NSString *scope=KHCurrentScope();if(!scope||!KHUID(uid)||!KHReg(region))return;
    NSString *request=[NSString stringWithFormat:@"%@|%@|%@",scope,uid,region];if([KHURequest isEqual:request])return;
    KHURequest=request;NSUInteger epoch=KHEpoch,generation=++KHULoadGeneration;__weak UIView *weak=host;
    dispatch_async(KHQueue(),^{NSDictionary *summary=KHSummary(scope,uid,region);dispatch_async(dispatch_get_main_queue(),^{if(epoch!=KHEpoch||generation!=KHULoadGeneration||![scope isEqual:KHCurrentScope()]||![uid isEqual:[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"]])return;KHUStorageFailed=!summary;KHUSnapshot=summary;NSDictionary *profile=summary[@"profile"];if(profile&&![KDProfileUID isEqual:uid]){NSMutableDictionary *saved=[profile[@"stats"]mutableCopy];if(saved[@"accountStatus"])saved[@"accountStatusCached"]=@YES;KDSetProfile(weak,uid,profile[@"name"],region,saved);}else KHUAccept(summary,weak);});});
}
static void KHUBind(UIView *host,NSString *owner,NSString *license,NSString *region,NSString *uid){
    if(![KHScope(owner,license)isEqual:KHCurrentScope()]||![KHRegion isEqual:region]){KHOwner=owner.copy;KHLicense=license.copy;KHRegion=region.copy;KHEpoch++;KHUSnapshot=nil;KHURequest=nil;KHULoadGeneration++;KHUStorageFailed=NO;}
    KHURefresh(host,uid,region);
}
static void KHUStoreProfile(UIView *host,NSDictionary *profile,void(^completion)(NSDictionary *)){
    NSString *scope=KHCurrentScope();if(!scope||!profile){if(completion)completion(profile);return;}
    NSUInteger epoch=KHEpoch;NSTimeInterval observed=NSDate.date.timeIntervalSince1970;__weak UIView *weak=host;
    dispatch_async(KHQueue(),^{NSDictionary *merged=KHIngest(scope,profile,observed,YES);NSDictionary *summary=merged?KHSummary(scope,profile[@"uid"],profile[@"region"]):nil;
        dispatch_async(dispatch_get_main_queue(),^{if(epoch!=KHEpoch||![scope isEqual:KHCurrentScope()]||![profile[@"uid"]isEqual:[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"]])return;
            KHUStorageFailed=!merged;if(summary)KHUSnapshot=summary;if(completion)completion(merged?:profile);if(weak)KDUpdate(weak);
        });
    });
}
static NSDictionary *KHUDiskProfile(NSString *uid,NSString *owner,NSString *license,NSString *region){
    NSDictionary *summary=KHSummary(KHScope(owner,license),uid,region);return summary;
}
static void KHUStorageStatus(UIView *host){if(KHUStorageFailed)KDSetExistingLabel(host,0x465370D0,@"No se pudo guardar el historial en este iPhone.");}
static void KHUText(CALayer *parent,NSString *text,CGRect frame,CGFloat size,UIColor *color){CATextLayer *l=CATextLayer.layer;l.string=text;l.fontSize=size;l.foregroundColor=color.CGColor;l.frame=frame;l.contentsScale=MAX(1,parent.contentsScale);l.truncationMode=kCATruncationEnd;[parent addSublayer:l];}
static CAShapeLayer *KHUPath(CALayer *parent,UIBezierPath *path,UIColor *color,CGFloat width,NSString *name){CAShapeLayer *l=CAShapeLayer.layer;l.name=name;l.path=path.CGPath;l.fillColor=UIColor.clearColor.CGColor;l.strokeColor=color.CGColor;l.lineWidth=width;l.lineJoin=kCALineJoinRound;l.lineCap=kCALineCapRound;[parent addSublayer:l];return l;}
static BOOL KHUModeVisible(UIView *host){return KDS24Visible([host viewWithTag:0x46538044])||(KHUCurveMode<0&&KDS24Visible([host viewWithTag:KD_PLOT]));}
static void KHUChart(UIView *host,BOOL br,BOOL animate){
    if(KHUCurveMode>=0)br=KHUCurveMode==1;
    UIView *plot=[host viewWithTag:KD_PLOT];if(!plot||plot.bounds.size.width<40||plot.bounds.size.height<50)return;
    BOOL active=[KDProfileUID isEqual:[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"]];
    NSString *mode=br?@"BR":@"DE";NSMutableArray *rows=NSMutableArray.new;
    if(active&&KHUMatches())[rows addObjectsFromArray:KHUSnapshot[@"history"][mode]?:@[]];
    NSDictionary *current=active?KDS24Row(KDProfileStats,br):@{};
    if(KHCount(current[@"updatedAt"])){
        NSDictionary *raw=br?KDProfileStats[@"brRanked"]:KDProfileStats[@"csRanked"];
        if(raw&&![rows.lastObject isEqual:raw])[rows addObject:raw];
    }
    if(rows.count>32)[rows removeObjectsInRange:NSMakeRange(0,rows.count-32)];
    BOOL demo=rows.count==0;NSDictionary *latest=demo?@{}:(br?KDS24BRTotal(rows.lastObject):rows.lastObject);
    NSArray *metrics=KDS24Metrics(latest,br);id kd=KDS24Ratio(latest[@"kills"],latest[@"deaths"],NO);
    NSInteger win=br?1:3;NSArray *values=@[kd?:NSNull.null,metrics[0],metrics[win]];
    NSDictionary *previous=KHUPrevious(mode,latest)?:@{};NSArray *oldMetrics=KDS24Metrics(previous,br);id oldKD=KDS24Ratio(previous[@"kills"],previous[@"deaths"],NO);
    NSArray *old=@[oldKD?:NSNull.null,oldMetrics[0],oldMetrics[win]];
    for(NSInteger i=0;i<3;i++){
        KDSetExistingLabel(host,KD_CURRENT+i,demo?@[@"2.50",@"45%",@"30%"][i]:i?KDS24Percent(values[i]):KDS24Number(values[i]));
        KDSetExistingLabel(host,0x46535080+i,demo?@"DEMO":KDS24Delta(old[i],values[i],i>0));
        UILabel *value=(id)[host viewWithTag:KD_CURRENT+i];if([value isKindOfClass:UILabel.class]){value.adjustsFontSizeToFitWidth=YES;value.minimumScaleFactor=.55;}
        UIView *metric=[host viewWithTag:0x4653A020+i];if(i==1)for(UIView *v in metric.subviews)if([v isKindOfClass:UILabel.class]&&v.tag==0&&v.frame.origin.y<30)((UILabel *)v).text=br?@"Headshot kills %":@"Headshot %";
    }
    NSArray *key=@[KHCurrentScope()?:@"",active?KDProfileUID?:@"":@"",active?KDProfileRegion?:@"":@"",mode,rows,@(plot.bounds.size.width),@(plot.bounds.size.height),@(KHUStorageFailed)];
    static const void *chartKey=&chartKey;
    CALayer *oldRoot=nil;for(CALayer *l in plot.layer.sublayers)if([l.name isEqual:@"kernal.history24.chart"]){oldRoot=l;break;}
    if(oldRoot&&[objc_getAssociatedObject(plot,chartKey)isEqual:key])return;
    // Render within the ORIGINAL plot. No image or covering UIView is added.
    for(UIView *v in plot.subviews.copy)[v removeFromSuperview];for(CALayer *l in plot.layer.sublayers.copy)[l removeFromSuperlayer];
    CALayer *root=CALayer.layer;root.name=@"kernal.history24.chart";root.frame=plot.bounds;root.contentsScale=MAX(1,host.traitCollection.displayScale);[plot.layer addSublayer:root];objc_setAssociatedObject(plot,chartKey,key,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGFloat w=plot.bounds.size.width,h=plot.bounds.size.height;CGRect graph=CGRectMake(6,26,w-12,MAX(30,h-51));
    UIColor *muted=[UIColor colorWithRed:.60 green:.69 blue:.73 alpha:1];
    NSString *heading=demo?@"CURVA PREDETERMINADA · DEMO":[NSString stringWithFormat:@"%@ · %lu LECTURAS REALES · 7 DÍAS",mode,(unsigned long)rows.count];
    if(!demo&&rows.count==1)heading=[NSString stringWithFormat:@"%@ · 1 LECTURA REAL · BASE DEMO",mode];
    if(KHUStorageFailed)heading=@"LECTURA ACTUAL · HISTORIAL NO DISPONIBLE";
    KHUText(root,heading,CGRectMake(0,0,w,16),7,muted);
    UIBezierPath *grid=UIBezierPath.bezierPath;for(int i=0;i<5;i++){CGFloat y=graph.origin.y+graph.size.height*i/4;[grid moveToPoint:CGPointMake(graph.origin.x,y)];[grid addLineToPoint:CGPointMake(CGRectGetMaxX(graph),y)];}KHUPath(root,grid,[UIColor colorWithRed:.05 green:.16 blue:.21 alpha:.8],.5,@"grid");
    for(int series=0;series<3;series++){
        UIColor *color=KDColor(series);UIBezierPath *base=KDPath(graph,series);
        if(demo||rows.count<2){CAShapeLayer *baseline=KHUPath(root,base,[color colorWithAlphaComponent:demo?1:.78],demo?2.4:2.1,@"base-demo");baseline.lineDashPattern=demo?nil:@[@4,@3];baseline.shadowColor=color.CGColor;baseline.shadowRadius=3;baseline.shadowOpacity=.45;baseline.shadowOffset=CGSizeZero;}
        NSMutableArray *samples=NSMutableArray.new;double maximum=1;
        for(NSDictionary *raw in rows){NSDictionary *row=br?KDS24BRTotal(raw):raw;NSArray *m=KDS24Metrics(row,br);id n=series==0?KDS24Ratio(row[@"kills"],row[@"deaths"],NO):m[series==1?0:win];[samples addObject:n?:NSNull.null];if(series==0&&[n isKindOfClass:NSNumber.class])maximum=MAX(maximum,[n doubleValue]*1.15);}
        UIBezierPath *path=UIBezierPath.bezierPath;BOOL segment=NO;
        for(NSUInteger j=0;j<samples.count;j++){id n=samples[j];if(![n isKindOfClass:NSNumber.class]){segment=NO;continue;}
            double normalized=series?[n doubleValue]:[n doubleValue]/maximum;normalized=MAX(0,MIN(1,normalized));
            CGPoint p=CGPointMake(graph.origin.x+graph.size.width*(samples.count==1?1:(double)j/(samples.count-1)),CGRectGetMaxY(graph)-graph.size.height*normalized);
            if(segment)[path addLineToPoint:p];else[path moveToPoint:p];segment=YES;
            UIBezierPath *dot=[UIBezierPath bezierPathWithOvalInRect:CGRectMake(p.x-2.3,p.y-2.3,4.6,4.6)];CAShapeLayer *point=KHUPath(root,dot,color,0,@"reading-dot");point.fillColor=color.CGColor;point.shadowColor=color.CGColor;point.shadowRadius=3;point.shadowOpacity=.5;point.shadowOffset=CGSizeZero;
        }
        CAShapeLayer *line=KHUPath(root,path,color,2.4,@"real-readings");line.shadowColor=color.CGColor;line.shadowRadius=4;line.shadowOpacity=.5;line.shadowOffset=CGSizeZero;
        if(animate&&!UIAccessibilityIsReduceMotionEnabled()&&KDS24Visible(plot)){CABasicAnimation *a=[CABasicAnimation animationWithKeyPath:@"strokeEnd"];a.fromValue=@0;a.toValue=@1;a.duration=.50;a.timingFunction=[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];[line addAnimation:a forKey:@"r24.chart"];} 
        UIView *spark=[host viewWithTag:0x4653A030+series];
        if(spark){for(UIView *v in spark.subviews.copy)[v removeFromSuperview];for(CALayer *l in spark.layer.sublayers.copy)[l removeFromSuperlayer];UIBezierPath *small=UIBezierPath.bezierPath;BOOL has=NO;for(NSUInteger j=0;j<samples.count;j++){id n=samples[j];if(![n isKindOfClass:NSNumber.class]){has=NO;continue;}double f=series?[n doubleValue]:[n doubleValue]/maximum;CGPoint p=CGPointMake(spark.bounds.size.width*(samples.count==1?1:(double)j/(samples.count-1)),spark.bounds.size.height*(1-MAX(0,MIN(1,f))));if(has)[small addLineToPoint:p];else[small moveToPoint:p];has=YES;}KHUPath(spark.layer,small,color,1.6,@"history-spark");}
    }
    if(demo)KHUText(root,@"Consulta un ID · curva de demostración",CGRectMake(0,h-13,w,13),6.3,muted);
    if(!demo){NSDateFormatter *f=NSDateFormatter.new;f.dateFormat=@"dd/MM HH:mm";NSString *first=[f stringFromDate:[NSDate dateWithTimeIntervalSince1970:[rows.firstObject[@"updatedAt"]doubleValue]]],*last=[f stringFromDate:[NSDate dateWithTimeIntervalSince1970:[rows.lastObject[@"updatedAt"]doubleValue]]];KHUText(root,[NSString stringWithFormat:@"%@  →  %@ · orden de consulta",first,last],CGRectMake(0,h-13,w,12),6.2,muted);}
}
