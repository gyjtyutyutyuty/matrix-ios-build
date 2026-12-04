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
    return [mode isEqual:@"BR"]?KDS27BRTotal(raw?:@{}):raw;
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
static BOOL KHUModeVisible(UIView *host){return KDS27Visible([host viewWithTag:0x46538044])||(KHUCurveMode<0&&KDS27Visible([host viewWithTag:KD_PLOT]));}
static const void *KHUAgeKey=&KHUAgeKey;
static NSInteger KHUTenure(NSDictionary *summary,NSTimeInterval now){double first=[summary[@"firstSeen"]doubleValue];return isfinite(first)&&first>=1577836800&&isfinite(now)?MAX(1,(NSInteger)floor(MAX(0,now-first)/86400)+1):0;}
static NSInteger KHUCurrentAge(void){return KHUMatches()?KHUTenure(KHUSnapshot,NSDate.date.timeIntervalSince1970):0;}
static void KHUBadge(UIView *host,NSInteger days){
    UIButton *b=(id)[host viewWithTag:0x46535055];if(![b isKindOfClass:UIButton.class])return;
    NSString *title=days?[NSString stringWithFormat:@"%ld %@",(long)days,days==1?@"día":@"días"]:@"--";
    [b setTitle:title forState:UIControlStateNormal];b.titleLabel.adjustsFontSizeToFitWidth=YES;b.titleLabel.minimumScaleFactor=.55;b.userInteractionEnabled=NO;
    b.accessibilityTraits=UIAccessibilityTraitStaticText;b.accessibilityLabel=@"Tiempo de este ID en KERNAL";
    b.accessibilityValue=days?[NSString stringWithFormat:@"%@; %ld días con información guardada",title,(long)[KHUSnapshot[@"savedDayCount"]integerValue]]:@"Sin registro guardado";
}
static void KHUAgeTick(UIView *host){
    UIView *plot=[host viewWithTag:KD_PLOT];if(!plot)return;NSInteger days=KHUCurrentAge();KHUBadge(host,days);
    if(![objc_getAssociatedObject(plot,KHUAgeKey)isEqual:@(days)]){KDS27Coordinator *s=objc_getAssociatedObject(host,KDS27Key);KHUChart(host,s.br,NO);}
}
static double KHUSharedKDMaximum(void){
    double maximum=5;for(int br=0;br<2;br++){
        NSArray *rows=KHUMatches()?KHUSnapshot[@"history"][br?@"BR":@"DE"]:@[];
        for(NSDictionary *raw in rows){NSDictionary *row=br?KDS27BRTotal(raw):raw;NSNumber *n=KDS27Ratio(row[@"kills"],row[@"deaths"],NO);if(n)maximum=MAX(maximum,n.doubleValue*1.12);}
        NSDictionary *row=KDS27Row(KDProfileStats,br);NSNumber *n=KDS27Ratio(row[@"kills"],row[@"deaths"],NO);if(n)maximum=MAX(maximum,n.doubleValue*1.12);
    }return maximum;
}
// A deterministic, orientative bootstrap shape, not reconstructed match history.
// Never persisted, used in deltas, or substituted for actual metric values.
static NSArray *KHUMetricValues(NSDictionary *raw,BOOL br){NSDictionary *row=br?KDS27BRTotal(raw):raw;NSArray *m=KDS27Metrics(row,br);return @[KDS27Ratio(row[@"kills"],row[@"deaths"],NO)?:NSNull.null,m[0],m[br?1:3]];}
static BOOL KHUInitialEstimate(NSArray *rows,BOOL br){
    NSMutableArray *first=[@[NSNull.null,NSNull.null,NSNull.null]mutableCopy];BOOL known=NO;
    for(NSDictionary *row in rows){NSArray *v=KHUMetricValues(row,br);for(int i=0;i<3;i++)if([v[i]isKindOfClass:NSNumber.class]){known=YES;if(first[i]==NSNull.null)first[i]=v[i];else if(fabs([v[i]doubleValue]-[first[i]doubleValue])>1e-10)return NO;}}
    return known;
}
static NSArray<NSNumber *> *KHUEstimateValues(NSDictionary *row,BOOL br,NSInteger series,double kdMaximum){
    NSArray *m=KDS27Metrics(row,br);id raw=series?m[series==1?0:(br?1:3)]:KDS27Ratio(row[@"kills"],row[@"deaths"],NO);if(![raw isKindOfClass:NSNumber.class])return @[];
    double target=MAX(0,MIN(1,series?[raw doubleValue]:[raw doubleValue]/kdMaximum));
    double k=[KDCount(row[@"kills"])doubleValue],d=[KDCount(row[@"deaths"])doubleValue];
    double n=series==0?k+d:[KDCount(row[series==1?(br?@"kills":@"hitcount"):@"gamesplayed"])doubleValue];
    double support=sqrt(MAX(0,n)/(MAX(0,n)+25));
    double p=MAX(0,MIN(1,[raw doubleValue])),smooth=(p*MAX(0,n)+.5)/(MAX(0,n)+1);
    double dispersion=series?sqrt(smooth*(1-smooth)/(MAX(0,n)+2)):(k>0&&d>0?[raw doubleValue]*sqrt(1/k+1/d)/kdMaximum:0);
    // A bounded visual prior plus sample-size dispersion, not a confidence band.
    double amplitude=MIN(.30,MAX(.05,2*dispersion+.08*(1-support)));
    double start=target*(.58+.22*support);NSMutableArray *values=NSMutableArray.new;
    for(int i=0;i<9;i++){double t=i/8.0,center=target+(start-target)*(1-t)*(1-t);double wave=amplitude*sin(M_PI*t)*sin((1.7+.35*series)*M_PI*t+.4+1.1*series+(br?.7:0));[values addObject:@(MAX(0,MIN(1,center+wave)))];}
    values[8]=@(target);return values;
}
static UIBezierPath *KHUSmoothEstimate(NSArray<NSNumber *> *values,CGRect frame){
    UIBezierPath *path=UIBezierPath.bezierPath;if(values.count<2)return path;CGPoint points[9];NSUInteger count=MIN(9,values.count);
    for(NSUInteger i=0;i<count;i++)points[i]=CGPointMake(frame.origin.x+frame.size.width*i/(count-1),CGRectGetMaxY(frame)-frame.size.height*values[i].doubleValue);
    [path moveToPoint:points[0]];for(NSUInteger i=0;i<count-1;i++){
        CGPoint a=points[i],b=points[i+1],before=points[i?i-1:0],after=points[MIN(i+2,count-1)];CGFloat lo=MIN(a.y,b.y),hi=MAX(a.y,b.y);
        CGPoint c1=CGPointMake(a.x+(b.x-before.x)/6,MAX(lo,MIN(hi,a.y+(b.y-before.y)/6))),c2=CGPointMake(b.x-(after.x-a.x)/6,MAX(lo,MIN(hi,b.y-(after.y-a.y)/6)));
        [path addCurveToPoint:b controlPoint1:c1 controlPoint2:c2];
    }return path;
}

static void KHUChart(UIView *host,BOOL br,BOOL animate){
    if(KHUCurveMode>=0)br=KHUCurveMode==1;
    UIView *plot=[host viewWithTag:KD_PLOT];if(!plot||plot.bounds.size.width<40||plot.bounds.size.height<50)return;
    BOOL active=[KDProfileUID isEqual:[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"]];
    NSInteger age=KHUCurrentAge(),savedDays=KHUMatches()?[KHUSnapshot[@"savedDayCount"]integerValue]:0;KHUBadge(host,age);objc_setAssociatedObject(plot,KHUAgeKey,@(age),OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSString *mode=br?@"BR":@"DE";NSMutableArray *rows=NSMutableArray.new;
    if(active&&KHUMatches())[rows addObjectsFromArray:KHUSnapshot[@"history"][mode]?:@[]];
    NSDictionary *current=active?KDS27Row(KDProfileStats,br):@{};
    if(KHCount(current[@"updatedAt"])){NSDictionary *raw=br?KDProfileStats[@"brRanked"]:KDProfileStats[@"csRanked"];if(raw&&![rows containsObject:raw])[rows addObject:raw];}
    [rows sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){return [a[@"updatedAt"]compare:b[@"updatedAt"]];}];
    BOOL demo=rows.count==0&&!active,single=rows.count==1,estimate=active&&KHUInitialEstimate(rows,br);NSDictionary *latest=rows.count?(br?KDS27BRTotal(rows.lastObject):rows.lastObject):@{};
    NSArray *metrics=KDS27Metrics(latest,br);id kd=KDS27Ratio(latest[@"kills"],latest[@"deaths"],NO);NSInteger win=br?1:3;NSArray *values=@[kd?:NSNull.null,metrics[0],metrics[win]];
    NSDictionary *previous=KHUPrevious(mode,latest)?:@{};NSArray *oldMetrics=KDS27Metrics(previous,br);id oldKD=KDS27Ratio(previous[@"kills"],previous[@"deaths"],NO);NSArray *old=@[oldKD?:NSNull.null,oldMetrics[0],oldMetrics[win]];
    for(NSInteger i=0;i<3;i++){
        KDSetExistingLabel(host,KD_CURRENT+i,demo?@[@"2.50",@"45%",@"30%"][i]:i?KDS27Percent(values[i]):KDS27Number(values[i]));
        KDSetExistingLabel(host,0x46535080+i,demo?@"DEMO":KDS27Delta(old[i],values[i],i>0));
        UILabel *value=(id)[host viewWithTag:KD_CURRENT+i];if([value isKindOfClass:UILabel.class]){value.adjustsFontSizeToFitWidth=YES;value.minimumScaleFactor=.55;}
        UIView *metric=[host viewWithTag:0x4653A020+i];if(i==1)for(UIView *v in metric.subviews)if([v isKindOfClass:UILabel.class]&&v.tag==0&&v.frame.origin.y<30)((UILabel *)v).text=br?@"Headshot kills %":@"Headshot %";
    }
    double kdMaximum=active?KHUSharedKDMaximum():5;
    NSArray *key=@[KHCurrentScope()?:@"",active?KDProfileUID?:@"":@"",active?KDProfileRegion?:@"":@"",mode,rows,@(estimate),@(age),@(savedDays),@(kdMaximum),@(plot.bounds.size.width),@(plot.bounds.size.height),@(KHUStorageFailed)];
    static const void *chartKey=&chartKey;CALayer *oldRoot=nil;for(CALayer *l in plot.layer.sublayers)if([l.name isEqual:@"kernal.history27.chart"]){oldRoot=l;break;}
    if(oldRoot&&[objc_getAssociatedObject(plot,chartKey)isEqual:key])return;
    for(UIView *v in plot.subviews.copy)[v removeFromSuperview];for(CALayer *l in plot.layer.sublayers.copy)[l removeFromSuperlayer];
    CALayer *root=CALayer.layer;root.name=@"kernal.history27.chart";root.frame=plot.bounds;root.contentsScale=MAX(1,host.traitCollection.displayScale);[plot.layer addSublayer:root];objc_setAssociatedObject(plot,chartKey,key,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGFloat w=plot.bounds.size.width,h=plot.bounds.size.height;CGRect graph=CGRectMake(6,26,w-12,MAX(30,h-51));UIColor *muted=[UIColor colorWithRed:.60 green:.69 blue:.73 alpha:1];
    NSString *heading=demo?@"CURVA PREDETERMINADA · DEMO":[NSString stringWithFormat:@"%@ · %@ · %ld %@ CON DATOS",mode,rows.count?(single?@"VALORES ACTUALES":@"HISTORIAL REAL"):@"SIN ESTADÍSTICAS",(long)savedDays,savedDays==1?@"DÍA":@"DÍAS"];
    if(estimate)heading=[NSString stringWithFormat:@"%@ · ESTIMACIÓN INICIAL · %ld %@ CON DATOS",mode,(long)savedDays,savedDays==1?@"DÍA":@"DÍAS"];
    if(KHUStorageFailed)heading=@"LECTURA ACTUAL · HISTORIAL NO DISPONIBLE";KHUText(root,heading,CGRectMake(0,0,w,16),7,muted);
    UIBezierPath *grid=UIBezierPath.bezierPath;for(int i=0;i<5;i++){CGFloat y=graph.origin.y+graph.size.height*i/4;[grid moveToPoint:CGPointMake(graph.origin.x,y)];[grid addLineToPoint:CGPointMake(CGRectGetMaxX(graph),y)];}KHUPath(root,grid,[UIColor colorWithRed:.05 green:.16 blue:.21 alpha:.8],.5,@"grid");
    double first=[rows.firstObject[@"updatedAt"]doubleValue],last=[rows.lastObject[@"updatedAt"]doubleValue];
    for(int series=0;series<3;series++){
        UIColor *color=KDColor(series);if(demo){CAShapeLayer *base=KHUPath(root,KDPath(graph,series),color,2.4,@"base-demo");base.shadowColor=color.CGColor;base.shadowRadius=3;base.shadowOpacity=.45;base.shadowOffset=CGSizeZero;}
        NSMutableArray *samples=NSMutableArray.new;for(NSDictionary *raw in rows){NSDictionary *row=br?KDS27BRTotal(raw):raw;NSArray *m=KDS27Metrics(row,br);id n=series==0?KDS27Ratio(row[@"kills"],row[@"deaths"],NO):m[series==1?0:win];[samples addObject:n?:NSNull.null];}
        UIBezierPath *path=UIBezierPath.bezierPath;BOOL segment=NO;
        for(NSUInteger j=0;j<samples.count;j++){
            id n=samples[j];if(![n isKindOfClass:NSNumber.class]){segment=NO;continue;}if(estimate&&j+1<samples.count)continue;
            double f=MAX(0,MIN(1,series?[n doubleValue]:[n doubleValue]/kdMaximum));CGFloat x=graph.origin.x+graph.size.width*(last>first?([rows[j][@"updatedAt"]doubleValue]-first)/(last-first):1);CGPoint p=CGPointMake(x,CGRectGetMaxY(graph)-graph.size.height*f);
            // One reading is an ACTUAL-VALUE guide, never a fabricated trend.
            if(single){[path moveToPoint:CGPointMake(graph.origin.x,p.y)];[path addLineToPoint:p];}else if(segment)[path addLineToPoint:p];else[path moveToPoint:p];segment=YES;
            UIBezierPath *dot=[UIBezierPath bezierPathWithOvalInRect:CGRectMake(p.x-2.3,p.y-2.3,4.6,4.6)];CAShapeLayer *point=KHUPath(root,dot,color,0,@"reading-dot");point.fillColor=color.CGColor;point.shadowColor=color.CGColor;point.shadowRadius=3;point.shadowOpacity=.5;point.shadowOffset=CGSizeZero;
        }
        NSArray *estimated=estimate?KHUEstimateValues(latest,br,series,kdMaximum):@[];
        if(estimate)path=KHUSmoothEstimate(estimated,graph);
        CAShapeLayer *line=KHUPath(root,path,color,2.4,estimate?@"initial-estimate":single?@"current-value":@"real-readings");if(estimate||single)line.lineDashPattern=@[@5,@3];line.shadowColor=color.CGColor;line.shadowRadius=4;line.shadowOpacity=.5;line.shadowOffset=CGSizeZero;
        if(animate&&!UIAccessibilityIsReduceMotionEnabled()&&KDS27Visible(plot)){CABasicAnimation *a=[CABasicAnimation animationWithKeyPath:@"strokeEnd"];a.fromValue=@0;a.toValue=@1;a.duration=.50;a.timingFunction=[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];[line addAnimation:a forKey:@"r27.chart"];}
        UIView *spark=[host viewWithTag:0x4653A030+series];if(spark){for(UIView *v in spark.subviews.copy)[v removeFromSuperview];for(CALayer *l in spark.layer.sublayers.copy)[l removeFromSuperlayer];UIBezierPath *small=UIBezierPath.bezierPath;BOOL has=NO;for(NSUInteger j=0;j<samples.count;j++){id n=samples[j];if(![n isKindOfClass:NSNumber.class]){has=NO;continue;}double f=MAX(0,MIN(1,series?[n doubleValue]:[n doubleValue]/kdMaximum));CGFloat x=spark.bounds.size.width*(last>first?([rows[j][@"updatedAt"]doubleValue]-first)/(last-first):1);CGPoint p=CGPointMake(x,spark.bounds.size.height*(1-f));if(single){[small moveToPoint:CGPointMake(0,p.y)];[small addLineToPoint:p];}else if(has)[small addLineToPoint:p];else[small moveToPoint:p];has=YES;}if(estimate)small=KHUSmoothEstimate(estimated,spark.bounds);CAShapeLayer *mini=KHUPath(spark.layer,small,color,1.6,@"history-spark");if(estimate)mini.lineDashPattern=@[@3,@2];}
    }
    if(demo)KHUText(root,@"Consulta un ID · curva de demostración",CGRectMake(0,h-13,w,13),6.3,muted);
    else if(rows.count){NSDateFormatter *f=NSDateFormatter.new;f.dateFormat=@"dd/MM HH:mm";NSString *start=[f stringFromDate:[NSDate dateWithTimeIntervalSince1970:first]],*end=[f stringFromDate:[NSDate dateWithTimeIntervalSince1970:last]];KHUText(root,estimate?[NSString stringWithFormat:@"Último punto: dato actual · %@",end]:single?[NSString stringWithFormat:@"Última lectura: %@",end]:[NSString stringWithFormat:@"%@ → %@",start,end],CGRectMake(0,h-13,w,12),6.2,muted);}
}
