// Native presentation with private per-ID history. No activation changes or
// writes to engine/game state; demo curves are explicitly marked.
#import <UIKit/UIKit.h>
#import "KernalHistoryStoreR28.m"
#import <objc/runtime.h>
#import <math.h>
#include <string.h>
#include <stdlib.h>
#import "KernalRanks.m"
#define KD_PLOT 0x46535060
#define KD_CURRENT 0x46535070
#define KD_METRIC 0x4653A020
#define KD_CLOTHING 0x46535410
#define KD_GRAPH_PREVIEW 0x4b440101
#define KD_METRIC_PREVIEW 0x4b440102
#define KD_CLOTH_PREVIEW 0x4b440103
#define KD_DEFAULT_BADGE 0x4b440104
#define KD_PROFILE_PLOT 0x4b440105
#define KD_PROFILE_METRIC 0x4b440106
#define KD_PROFILE_CARD 0x4b440110
static const void *KDHookKey = &KDHookKey;
static void KWUpdate(UIView *host);
static NSString *KDProfileUID;
static NSString *KDProfileName;
static NSString *KDProfileRegion;
static NSDictionary *KDProfileStats;
static NSMutableDictionary<NSString *,UIImage *> *KDProfileImages;
static NSString *KDCompactLikes(id value) {
    NSString *raw=[value isKindOfClass:NSString.class]?value:
        ([value isKindOfClass:NSNumber.class]?[value stringValue]:nil);
    if(!raw.length||raw.length>10||[raw rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet.invertedSet].location!=NSNotFound)return @"--";
    long long n=raw.longLongValue;
    if(n<1000)return raw;
    long long scale=n>=1000000?1000000:1000;
    long long whole=n/scale,decimal=(n%scale)/(scale/10);
    return decimal?[NSString stringWithFormat:@"%lld.%lld%@",whole,decimal,scale==1000?@"k":@"m"]:
        [NSString stringWithFormat:@"%lld%@",whole,scale==1000?@"k":@"m"];
}
static UIImage *KDDimBanner(UIImage *image) { return image; }
static UIImage *KDBannerForCard(UIImage *image,CGSize size,CGFloat scale) {
    if(!image||size.width<1||size.height<1)return image;
    scale=MIN(3,MAX(1,scale));
    UIGraphicsBeginImageContextWithOptions(size,NO,scale);
    CGContextRef context=UIGraphicsGetCurrentContext();CGContextSetInterpolationQuality(context,kCGInterpolationHigh);
    CGFloat factor=MAX(size.width/image.size.width,size.height/image.size.height);
    CGRect dst=CGRectMake((size.width-image.size.width*factor)*.5,(size.height-image.size.height*factor)*.5,image.size.width*factor,image.size.height*factor);
    [image drawInRect:dst];
    // Keep details visible, with localized contrast under the existing text.
    CGFloat locations[]={0,.55,1};CGFloat colors[]={0,0,0,.35,0,0,0,.22,0,0,0,.38};
    CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();CGGradientRef gradient=CGGradientCreateWithColorComponents(space,colors,locations,3);
    CGContextDrawLinearGradient(context,gradient,CGPointZero,CGPointMake(size.width,0),0);
    CGGradientRelease(gradient);CGColorSpaceRelease(space);
    UIImage *result=UIGraphicsGetImageFromCurrentImageContext();UIGraphicsEndImageContext();return result;
}
static const void *KDBannerSourceKey=&KDBannerSourceKey,*KDBannerRenderKey=&KDBannerRenderKey,*KDBannerSizeKey=&KDBannerSizeKey;
static void KDUpdate(UIView *host);
static void KDSetProfile(UIView *host,NSString *uid,NSString *name,NSString *region,NSDictionary *stats) {
    if(!NSThread.isMainThread||!host||!uid.length)return;
    KDProfileUID=uid.copy;
    KDProfileName=[name isKindOfClass:NSString.class]?[name substringToIndex:MIN(name.length,80)]:@"";
    KDProfileRegion=[region isKindOfClass:NSString.class]?[region substringToIndex:MIN(region.length,8)]:@"";
    KDProfileStats=[stats isKindOfClass:NSDictionary.class]?stats.copy:@{};
    KDProfileImages=NSMutableDictionary.new;
    KDUpdate(host);
}
static void KDSetProfileImage(UIView *host,NSString *uid,NSString *slot,UIImage *image) {
    if(!NSThread.isMainThread||![uid isEqualToString:KDProfileUID]||!image||!slot)return;
    KDProfileImages[slot]=[slot isEqualToString:@"BANNER"]?KDDimBanner(image):image;KDUpdate(host);
}
static UIColor *KDColor(NSInteger i) {
    return i==0 ? [UIColor colorWithRed:0 green:.77 blue:.96 alpha:1] :
           i==1 ? [UIColor colorWithRed:0 green:.85 blue:.32 alpha:1] :
                  [UIColor colorWithRed:.70 green:.10 blue:.98 alpha:1];
}
static UIColor *KDBg(void) {return [UIColor colorWithRed:.005 green:.023 blue:.033 alpha:1];}
static void KDText(NSString *text, CGRect rect, CGFloat size, UIColor *color, BOOL bold) {
    [text drawInRect:rect withAttributes:@{NSFontAttributeName:[UIFont systemFontOfSize:size weight:bold?UIFontWeightSemibold:UIFontWeightRegular],NSForegroundColorAttributeName:color}];
}
static const CGFloat KDValues[3][7] = {
    {.65,.55,.25,.48,.68,.56,.35}, {.27,.57,.78,.45,.30,.20,.14}, {.12,.24,.18,.27,.33,.52,.70}};
static UIBezierPath *KDPath(CGRect frame, NSInteger series) {
    CGPoint p[7];for(int i=0;i<7;i++)p[i]=CGPointMake(CGRectGetMinX(frame)+frame.size.width*i/6,CGRectGetMaxY(frame)-frame.size.height*KDValues[series][i]);
    UIBezierPath *path=UIBezierPath.bezierPath;[path moveToPoint:p[0]];
    for(int i=0;i<6;i++) {
        CGPoint before=p[i?i-1:0],after=p[i<5?i+2:6];
        CGPoint c1=CGPointMake(p[i].x+(p[i+1].x-before.x)/6,p[i].y+(p[i+1].y-before.y)/6);
        CGPoint c2=CGPointMake(p[i+1].x-(after.x-p[i].x)/6,p[i+1].y-(after.y-p[i].y)/6);
        [path addCurveToPoint:p[i+1] controlPoint1:c1 controlPoint2:c2];
    }
    return path;
}
@interface KDChartPreview : UIView @end
@implementation KDChartPreview
- (instancetype)initWithFrame:(CGRect)f {if((self=[super initWithFrame:f])){self.tag=KD_GRAPH_PREVIEW;self.backgroundColor=KDBg();self.userInteractionEnabled=NO;self.isAccessibilityElement=YES;self.accessibilityLabel=@"Vista previa sin datos reales. Curvas de demostración de K/D, Headshot y Win Rate.";}return self;}
- (void)drawRect:(CGRect)rect {
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    if(w<80||h<90)return;
    UIColor *muted=[UIColor colorWithRed:.63 green:.70 blue:.74 alpha:1];
    KDText(@"VISTA PREVIA · SIN DATOS REALES",CGRectMake(0,0,w,14),7,muted,YES);
    CGRect graph=CGRectMake(8,25,w-16,h-72);CGContextRef ctx=UIGraphicsGetCurrentContext();
    CGContextSaveGState(ctx);CGContextSetStrokeColorWithColor(ctx,[UIColor colorWithRed:.08 green:.23 blue:.30 alpha:.55].CGColor);CGContextSetLineWidth(ctx,.5);
    for(int i=0;i<5;i++){CGFloat y=graph.origin.y+graph.size.height*i/4;CGContextMoveToPoint(ctx,graph.origin.x,y);CGContextAddLineToPoint(ctx,CGRectGetMaxX(graph),y);}CGContextStrokePath(ctx);
    CGFloat dash[]={2,3};CGContextSetLineDash(ctx,0,dash,2);
    for(int i=0;i<7;i++){CGFloat x=graph.origin.x+graph.size.width*i/6;CGContextMoveToPoint(ctx,x,graph.origin.y);CGContextAddLineToPoint(ctx,x,CGRectGetMaxY(graph));}CGContextStrokePath(ctx);CGContextRestoreGState(ctx);
    for(int s=0;s<3;s++) {
        UIBezierPath *path=KDPath(graph,s),*fill=path.copy;
        [fill addLineToPoint:CGPointMake(CGRectGetMaxX(graph),CGRectGetMaxY(graph))];[fill addLineToPoint:CGPointMake(graph.origin.x,CGRectGetMaxY(graph))];[fill closePath];
        [[KDColor(s) colorWithAlphaComponent:.045] setFill];[fill fill];
        CGContextSaveGState(ctx);CGContextSetShadowWithColor(ctx,CGSizeZero,3,[KDColor(s) colorWithAlphaComponent:.38].CGColor);
        [KDColor(s) setStroke];path.lineWidth=1.6;[path stroke];CGContextRestoreGState(ctx);
        [KDColor(s) setFill];for(int i=0;i<7;i++){CGFloat x=graph.origin.x+graph.size.width*i/6,y=CGRectGetMaxY(graph)-graph.size.height*KDValues[s][i];[[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x-2,y-2,4,4)] fill];}
    }
    for(int i=0;i<7;i++){CGFloat x=graph.origin.x+graph.size.width*i/6;KDText([NSString stringWithFormat:@"D%d",i+1],CGRectMake(x-6,CGRectGetMaxY(graph)+5,15,12),6.5,muted,NO);}
    KDText(@"Consulta tu Player ID para cargar tus datos reales",CGRectMake(8,h-20,w-16,16),7,muted,NO);
}
@end
@interface KDMetricPreview : UIView
@property(nonatomic) NSInteger series;
@end
@implementation KDMetricPreview
- (instancetype)initWithFrame:(CGRect)f {if((self=[super initWithFrame:f])){self.tag=KD_METRIC_PREVIEW;self.backgroundColor=KDBg();self.userInteractionEnabled=NO;self.isAccessibilityElement=YES;}return self;}
- (void)setSeries:(NSInteger)s {_series=s;NSArray *values=@[@"2.50",@"45%",@"30%"];
 self.accessibilityLabel=[NSString stringWithFormat:@"%@ demo, no son datos reales",values[s]];[self setNeedsDisplay];}
- (void)drawRect:(CGRect)rect {
    NSArray *values=@[@"2.50",@"45%",@"30%"];
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height;UIColor *c=KDColor(self.series);
    KDText(values[self.series],CGRectMake(6,0,w-10,28),MIN(21,w*.32),c,YES);
    KDText(@"DEMO",CGRectMake(6,29,w-12,11),6.5,c,YES);
    CGRect graph=CGRectMake(6,45,w-18,MAX(4,h-49));UIBezierPath *p=KDPath(graph,self.series);[c setStroke];p.lineWidth=1.1;[p stroke];
}
@end
static NSArray<UIImage *> *KDClothingImages(void) {
    static NSArray *images;static dispatch_once_t once;
    dispatch_once(&once,^{
        NSBundle *bundle=[NSBundle bundleForClass:KDChartPreview.class];
        UIImage *source=[UIImage imageWithContentsOfFile:[bundle pathForResource:@"DefaultClothing" ofType:@"png"]];
        if(!source.CGImage){images=@[];return;}
        // Local reference approved by the user. Native crops, not API inventory.
        const CGRect crops[4]={{{54,1438},{166,140}},{{244,1434},{164,145}},{{475,1436},{96,144}},{{628,1464},{165,111}}};
        CGFloat sx=CGImageGetWidth(source.CGImage)/851.0,sy=CGImageGetHeight(source.CGImage)/1848.0;
        NSMutableArray *result=NSMutableArray.new;
        for(int i=0;i<4;i++){CGRect r=crops[i];r=CGRectMake(r.origin.x*sx,r.origin.y*sy,r.size.width*sx,r.size.height*sy);
            CGImageRef crop=CGImageCreateWithImageInRect(source.CGImage,r);if(!crop){images=@[];return;}
            [result addObject:[UIImage imageWithCGImage:crop scale:source.scale orientation:UIImageOrientationUp]];CGImageRelease(crop);}
        images=result.copy;
    });return images;
}
@interface KDClothingPreview : UIView
@property(nonatomic,strong) UIImageView *itemImage;
@property(nonatomic,strong) UILabel *itemName;
- (void)configure:(NSInteger)slot;
@end
@implementation KDClothingPreview
- (instancetype)initWithFrame:(CGRect)f {if((self=[super initWithFrame:f])) {
    self.tag=KD_CLOTH_PREVIEW;self.backgroundColor=KDBg();self.userInteractionEnabled=NO;self.clipsToBounds=YES;self.layer.cornerRadius=12;
    _itemImage=UIImageView.new;_itemImage.contentMode=UIViewContentModeScaleAspectFit;[self addSubview:_itemImage];
    _itemName=UILabel.new;_itemName.textAlignment=NSTextAlignmentCenter;_itemName.font=[UIFont systemFontOfSize:6.5 weight:UIFontWeightMedium];_itemName.textColor=[UIColor colorWithWhite:.8 alpha:1];[self addSubview:_itemName];
 }return self;}
- (void)configure:(NSInteger)slot {NSArray *images=KDClothingImages();if(images.count==4)self.itemImage.image=images[slot];self.itemName.text=@[@"HEAD",@"TOP",@"PANTS",@"SHOES"][slot];self.accessibilityLabel=[self.itemName.text stringByAppendingString:@" predeterminado, no es inventario consultado"];self.isAccessibilityElement=YES;}
- (void)layoutSubviews {[super layoutSubviews];CGFloat w=self.bounds.size.width,h=self.bounds.size.height;self.itemImage.frame=CGRectMake(4,3,w-8,MAX(0,h-19));self.itemName.frame=CGRectMake(2,h-16,w-4,13);}
@end
static BOOL KDRealValue(UILabel *label) {
    if(![label isKindOfClass:UILabel.class])return NO;
    NSString *text=[[(label.text?:@"") stringByReplacingOccurrencesOfString:@"%" withString:@""] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    text=[text stringByReplacingOccurrencesOfString:@"," withString:@"."];
    NSScanner *scanner=[NSScanner scannerWithString:text];scanner.locale=[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    double value;return [scanner scanDouble:&value]&&scanner.isAtEnd&&isfinite(value)&&value>=0;
}
static void KDFrame(UIView *view,CGRect frame) {if(!CGRectEqualToRect(view.frame,frame))view.frame=frame;}
static NSString *KDBoundedValue(id value,NSUInteger limit) {
    if([value isKindOfClass:NSNumber.class])value=[value stringValue];
    if(![value isKindOfClass:NSString.class])return @"--";
    NSString *text=[(NSString *)value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if(!text.length||[text isEqualToString:@"--"])return @"--";
    NSMutableString *safe=NSMutableString.new;
    for(NSUInteger i=0;i<text.length&&safe.length<limit;i++) {
        unichar c=[text characterAtIndex:i];
        if(![[NSCharacterSet controlCharacterSet] characterIsMember:c]) [safe appendFormat:@"%C",c];
    }
    return safe.length?safe.copy:@"--";
}
static void KDSetExistingLabel(UIView *host,NSInteger tag,NSString *value) {
    UIView *view=[host viewWithTag:tag];
    if([view isKindOfClass:UILabel.class])((UILabel *)view).text=value?:@"--";
}
static NSNumber *KDCount(id value) {
    if(![value isKindOfClass:NSNumber.class]||CFGetTypeID((__bridge CFTypeRef)value)==CFBooleanGetTypeID())return nil;
    double number=[value doubleValue];
    if(!(number>=0&&number<=2000000000.0&&floor(number)==number))return nil;
    return value;
}
static NSString *KDStatCount(id value) {
    NSNumber *number=KDCount(value);return number?[number stringValue]:@"--";
}
static NSString *KDStatRatio(id numerator,id denominator,BOOL percent) {
    NSNumber *a=KDCount(numerator),*b=KDCount(denominator);
    if(!a||!b||b.doubleValue<=0||(percent&&a.doubleValue>b.doubleValue))return @"--";
    return [NSString stringWithFormat:percent?@"%.2f%%":@"%.2f",a.doubleValue/b.doubleValue*(percent?100.0:1.0)];
}
static NSString *KDStatSurvival(id value) {
    // The provider's unit is not guaranteed across API versions; display its
    // numeric value verbatim instead of inventing a time conversion.
    return KDStatCount(value);
}
static void KDCard(UIView *host,NSInteger tag,NSString *text) {
    UIView *card=[host viewWithTag:tag];if(!card)return;
    UILabel *overlay=(UILabel *)[card viewWithTag:KD_PROFILE_CARD];
    if(!text.length){[overlay removeFromSuperview];return;}
    if(!overlay){overlay=UILabel.new;overlay.tag=KD_PROFILE_CARD;
        overlay.backgroundColor=KDBg();overlay.textColor=UIColor.whiteColor;
        overlay.numberOfLines=0;overlay.textAlignment=NSTextAlignmentCenter;
        overlay.font=[UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
        overlay.userInteractionEnabled=NO;overlay.isAccessibilityElement=YES;
        overlay.layer.cornerRadius=9;overlay.clipsToBounds=YES;[card addSubview:overlay];}
    overlay.text=text;KDFrame(overlay,card.bounds);[card bringSubviewToFront:overlay];
}
static void KDRemoveInjectedViews(UIView *root) {
    if(!root)return;
    NSSet<NSNumber *> *tags=[NSSet setWithArray:@[@(KD_GRAPH_PREVIEW),@(KD_METRIC_PREVIEW),@(KD_PROFILE_PLOT),@(KD_PROFILE_METRIC),@(KD_PROFILE_CARD)]];
    for(UIView *child in root.subviews.copy){
        if([tags containsObject:@(child.tag)]) [child removeFromSuperview];
        else KDRemoveInjectedViews(child);
    }
}
static void KDClassificationHeading(UIView *host) {
    UIView *card=[host viewWithTag:0x46538044];
    if(!card||card.bounds.size.width<64)return;
    UILabel *heading=nil;
    for(UIView *child in card.subviews) {
        if(![child isKindOfClass:UILabel.class])continue;
        UILabel *label=(UILabel *)child;
        if(child.tag==0x4b440120||[label.text isEqualToString:@"ANÁLISIS GENERAL"]||[label.text isEqualToString:@"ANALISIS GENERAL"]){heading=label;break;}
    }
    if(!heading)return;
    heading.tag=0x4b440120;heading.text=@"DE-CLASIFICATORIA";
    heading.font=[UIFont systemFontOfSize:9 weight:UIFontWeightSemibold];
    heading.textColor=[UIColor colorWithRed:0 green:.78 blue:1 alpha:1];
    heading.backgroundColor=UIColor.clearColor;heading.textAlignment=NSTextAlignmentCenter;
    heading.numberOfLines=1;heading.adjustsFontSizeToFitWidth=YES;heading.minimumScaleFactor=.8;
    CGFloat width=MIN(132,card.bounds.size.width-32);
    heading.frame=CGRectMake((card.bounds.size.width-width)/2,4,width,24);
    heading.autoresizingMask=UIViewAutoresizingFlexibleLeftMargin|UIViewAutoresizingFlexibleRightMargin;
    heading.layer.cornerRadius=12;heading.layer.borderWidth=1;
    heading.layer.borderColor=heading.textColor.CGColor;heading.clipsToBounds=YES;
    // Only the previous chart icon occupies this small leading header area.
    for(UIView *child in card.subviews)if(child!=heading&&child.frame.origin.x<30&&child.frame.origin.y<30&&child.bounds.size.width<=24&&child.bounds.size.height<=24)child.hidden=YES;
}
static NSDictionary *KHUPrevious(NSString *mode,NSDictionary *current);
static void KHUChart(UIView *host,BOOL br,BOOL animate);
static BOOL KHUModeVisible(UIView *host);
static void KHUAgeTick(UIView *host);
static void KHUStorageStatus(UIView *host);
#import "KernalStatsR28.m"
#import "KernalHistoryViewR28.m"
static void KDUpdate(UIView *host) {
    KLPruneLegacySyncFeedback(host);
    if(!NSThread.isMainThread||!host||!host.window)return;
    KWUpdate(host);
    // Remove only views injected by the previous profile/preview patch. The
    // original Performance Curve, metrics and Estado content stay untouched.
    KDRemoveInjectedViews(host);
    KDClassificationHeading(host);
    NSString *active=[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"];
    BOOL profileActive=KDProfileUID.length&&[KDProfileUID isEqualToString:active];
    KRUpdate(host,profileActive?KDProfileStats:@{});
    UIImageView *accountAvatar=(UIImageView *)[host viewWithTag:0x46535400];
    if([accountAvatar isKindOfClass:UIImageView.class]) {
        UIImage *avatar=profileActive?KDProfileImages[@"AVATAR"]:nil;
        accountAvatar.image=avatar;
        accountAvatar.clipsToBounds=YES;
        [host viewWithTag:0x46535401].hidden=avatar!=nil;
        // The existing card's backing layer displays the account banner behind
        // its original labels, avatar and clan panel. No covering views.
        UIView *card=accountAvatar.superview;
        UIImage *banner=profileActive?KDProfileImages[@"BANNER"]:nil;
        CGFloat displayScale=card.window.screen.scale?:UIScreen.mainScreen.scale;
        NSString *renderKey=[NSString stringWithFormat:@"%.2f:%.2f:%.2f",card.bounds.size.width,card.bounds.size.height,displayScale];
        UIImage *render=objc_getAssociatedObject(card,KDBannerRenderKey);
        if(objc_getAssociatedObject(card,KDBannerSourceKey)!=banner||![objc_getAssociatedObject(card,KDBannerSizeKey)isEqual:renderKey]) {
            render=KDBannerForCard(banner,card.bounds.size,displayScale);
            objc_setAssociatedObject(card,KDBannerSourceKey,banner,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(card,KDBannerRenderKey,render,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(card,KDBannerSizeKey,renderKey,OBJC_ASSOCIATION_COPY_NONATOMIC);
        }
        card.layer.contents=render?(__bridge id)render.CGImage:nil;
        card.layer.contentsScale=displayScale;card.layer.minificationFilter=kCAFilterTrilinear;card.layer.magnificationFilter=kCAFilterLinear;
        card.layer.contentsGravity=kCAGravityResizeAspectFill;
        card.clipsToBounds=YES;
    }
    if(profileActive) {
        // Estado already owns these labels. Fill their text in place; do not
        // add a card, background, image, or replacement view.
        NSString *uid=KDBoundedValue(KDProfileUID,20);
        NSString *name=KDBoundedValue(KDProfileName,80);
        NSString *region=KDBoundedValue(KDProfileRegion,8);
        NSString *level=KDBoundedValue(KDProfileStats[@"level"],16);
        NSString *liked=KDCompactLikes(KDProfileStats[@"liked"]);
        NSString *clan=KDBoundedValue(KDProfileStats[@"clanName"],48);
        NSString *clanLevel=KDBoundedValue(KDProfileStats[@"clanLevel"],12);
        NSString *members=KDBoundedValue(KDProfileStats[@"memberNum"],12);
        NSString *capacity=KDBoundedValue(KDProfileStats[@"capacity"],12);
        NSString *br=KDBoundedValue(KDProfileStats[@"rankingPoints"],20);
        NSString *cs=KDBoundedValue(KDProfileStats[@"csRankingPoints"],20);
        KDSetExistingLabel(host,0x46537000,uid);
        KDSetExistingLabel(host,0x46537001,name);
        KDSetExistingLabel(host,0x46537002,level);
        KDSetExistingLabel(host,0x46537003,liked);
        KDSetExistingLabel(host,0x46537004,region);
        KDSetExistingLabel(host,0x46537005,clan);
        NSString *accountStatus=KDProfileStats[@"accountStatus"];
        if(![@[@"Sin ban reportado",@"Ban reportado"] containsObject:accountStatus?:@""] )accountStatus=@"--";
        KDSetExistingLabel(host,0x46537008,accountStatus);
        NSString *clanSummary=[clanLevel isEqualToString:@"--"]?@"Nivel: --": [NSString stringWithFormat:@"Nivel: %@",clanLevel];
        clanSummary=[clanSummary stringByAppendingFormat:@"\nMiembros: %@%@",members,
            [capacity isEqualToString:@"--"]?@"": [@" / " stringByAppendingString:capacity]];
        KDSetExistingLabel(host,0x46537009,clanSummary);
        KDSetExistingLabel(host,0x4653700A,KDBoundedValue(KDProfileStats[@"releaseVersion"],24));

        // Reuse only the pre-existing Estado values for the selected mode.
        // The source screen owns the mode buttons and updates their selection
        // before this hook runs. Missing provider fields remain "--".
        NSArray *modeNames=@[@"solo",@"duo",@"squad"];
        NSInteger selectedMode=0;
        for(NSInteger i=0;i<3;i++){
            UIView *button=[host viewWithTag:0x46534010+i];
            if([button isKindOfClass:UIButton.class]&&((UIButton *)button).selected){selectedMode=i;break;}
        }
        NSDictionary *modes=[KDProfileStats[@"modes"] isKindOfClass:NSDictionary.class]?KDProfileStats[@"modes"]:@{};
        NSDictionary *mode=[modes[modeNames[selectedMode]] isKindOfClass:NSDictionary.class]?modes[modeNames[selectedMode]]:@{};
        id games=mode[@"gamesplayed"],wins=mode[@"wins"],kills=mode[@"kills"],deaths=mode[@"deaths"];
        id damage=mode[@"damage"],headshots=mode[@"headshotkills"];
        id damagePerGame=nil;
        NSNumber *damageCount=KDCount(damage),*gameCount=KDCount(games);
        if(damageCount&&gameCount&&gameCount.doubleValue>0)damagePerGame=@(damageCount.doubleValue/gameCount.doubleValue);
        NSString *values[19]={
            KDStatRatio(kills,deaths,NO),KDStatRatio(headshots,kills,YES),KDStatRatio(wins,games,YES),
            KDStatCount(games),KDStatCount(kills),KDStatCount(deaths),KDStatCount(damage),
            damagePerGame?[NSString stringWithFormat:@"%.2f",[damagePerGame doubleValue]]:@"--",
            KDStatCount(headshots),KDStatSurvival(mode[@"survivaltime"]),KDStatCount(wins),
            KDStatCount(mode[@"distancetravelled"]),KDStatCount(mode[@"headshots"]),
            KDStatCount(mode[@"highestkills"]),KDStatCount(mode[@"knockdown"]),
            KDStatCount(mode[@"pickups"]),KDStatCount(mode[@"revives"]),
            KDStatCount(mode[@"roadkills"]),KDStatCount(mode[@"topntimes"])
        };
        for(NSInteger i=0;i<19;i++)KDSetExistingLabel(host,0x46534400+i,values[i]);
        NSInteger reportFields[]={3,10,4,0,1,7};
        for(NSInteger i=0;i<6;i++)KDSetExistingLabel(host,0x46537020+i,values[reportFields[i]]);
        NSString *analysis[]={values[1],values[2],values[7],values[9]};
        for(NSInteger i=0;i<4;i++)KDSetExistingLabel(host,0x46537042+i*4,analysis[i]);
    }
    KDS28Update(host,profileActive?KDProfileStats:nil);
    UIView *row=[host viewWithTag:KD_CLOTHING];NSMutableArray<UIView *> *cells=NSMutableArray.new;
    for(UIView *v in row.subviews)if(![v isKindOfClass:UILabel.class]&&v.frame.origin.y>=30&&v.bounds.size.height>40&&v.layer.cornerRadius>0)[cells addObject:v];
    if(cells.count!=4)return;
    [cells sortUsingComparator:^NSComparisonResult(UIView *a,UIView *b){return a.frame.origin.x<b.frame.origin.x?NSOrderedAscending:a.frame.origin.x>b.frame.origin.x?NSOrderedDescending:NSOrderedSame;}];
    NSInteger fallback=0;
    for(int i=0;i<4;i++) {
        UIView *cell=cells[i];BOOL hasImage=NO;
        for(UIView *v in cell.subviews)if([v isKindOfClass:UIImageView.class]){UIImage *image=((UIImageView *)v).image;if(image&&!image.isSymbolImage)hasImage=YES;}
        UIView *preview=[cell viewWithTag:KD_CLOTH_PREVIEW];
        if(profileActive){
            NSString *slot=@[@"HEAD",@"TOP",@"PANTS",@"SHOES"][i];
            if(!preview){KDClothingPreview *v=[[KDClothingPreview alloc] initWithFrame:cell.bounds];preview=v;[cell addSubview:v];}
            KDClothingPreview *card=(KDClothingPreview *)preview;
            card.itemImage.image=KDProfileImages[slot];card.itemName.text=slot;
            card.accessibilityLabel=[NSString stringWithFormat:@"%@ del ID %@%@",slot,KDProfileUID,
                card.itemImage.image?@"":@", imagen pendiente o no disponible"];
            KDFrame(preview,cell.bounds);[cell bringSubviewToFront:preview];continue;
        }
        if(hasImage)[preview removeFromSuperview];
        else {fallback++;if(!preview){KDClothingPreview *v=[[KDClothingPreview alloc] initWithFrame:cell.bounds];[v configure:i];preview=v;[cell addSubview:v];}KDFrame(preview,cell.bounds);[cell bringSubviewToFront:preview];}
    }
    UILabel *badge=(UILabel *)[row viewWithTag:KD_DEFAULT_BADGE];
    if(!fallback||profileActive)[badge removeFromSuperview];
    else {if(!badge){badge=UILabel.new;badge.tag=KD_DEFAULT_BADGE;badge.text=@"DEFAULT";badge.font=[UIFont systemFontOfSize:6 weight:UIFontWeightSemibold];badge.textColor=KDColor(0);badge.textAlignment=NSTextAlignmentCenter;badge.layer.borderWidth=.6;badge.layer.borderColor=KDColor(0).CGColor;badge.layer.cornerRadius=7;badge.userInteractionEnabled=NO;[row addSubview:badge];}KDFrame(badge,CGRectMake(MAX(0,row.bounds.size.width-53),12,43,15));}
}static void KDHook(Class cls,NSString *name) {
    SEL selector=NSSelectorFromString(name);Method method=class_getInstanceMethod(cls,selector);
    if(!method)return;unsigned args=method_getNumberOfArguments(method);if(args!=2&&args!=3)return;
    char *result=method_copyReturnType(method);BOOL valid=!strcmp(result,"v");free(result);if(!valid)return;
    if(args==3){char *a=method_copyArgumentType(method,2);valid=a[0]=='@';free(a);if(!valid)return;}
    IMP original=method_getImplementation(method),wrapper;
    if(args==2)wrapper=imp_implementationWithBlock(^(UIView *nav){((void(*)(id,SEL))original)(nav,selector);KDUpdate(nav.superview);});
    else wrapper=imp_implementationWithBlock(^(UIView *nav,id payload){((void(*)(id,SEL,id))original)(nav,selector,payload);KDUpdate(nav.superview);});
    if(!class_addMethod(cls,selector,wrapper,method_getTypeEncoding(method)))method_setImplementation(class_getInstanceMethod(cls,selector),wrapper);
}
static void KDInstall(UIView *host,UIView *navigation) {
    Class cls=NSClassFromString(@"FFAssets34Stage5Navigation");if(!navigation||![navigation isKindOfClass:cls])return;
    if(!objc_getAssociatedObject(cls,KDHookKey)) {
        // Only existing UI callbacks, after their original operation. No timer.
        for(NSString *name in @[@"layoutSubviews",@"didMoveToWindow",@"ffStage5Action:",@"ffStage5Image:",@"ffStage3Apply:",@"ffStage4Apply:",@"ffStage4Mode:",@"ff53Poll:",@"ffStage52Tick:"])KDHook(cls,name);
        objc_setAssociatedObject(cls,KDHookKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    KDUpdate(host);
}
