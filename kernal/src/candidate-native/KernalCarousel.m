// Native presentation only. Original buttons and guarded selection actions stay
// responsible for state. Swiping never saves, activates or touches game files.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <math.h>
#define KW_WEAPON1 0x4653503e
#define KW_WEAPON2 0x4653503f
#define KW_TOGGLE  0x46535023
#define KW_SAVE    0x46535024
#define KW_ICON    0x4653A003
#define KW_CAROUSEL 0x4b570101
#define KW_HANDLE   0x4b570102
#define KW_SAVE_SKIN 0x4b570103
static const void *KWControlKey=&KWControlKey;

static id KWManager(void) {
    Class cls=NSClassFromString(@"SelectionManager");SEL shared=NSSelectorFromString(@"shared");
    if(!cls||![cls respondsToSelector:shared])return nil;
    return ((id(*)(id,SEL))objc_msgSend)(cls,shared);
}
static BOOL KWFlag(id object,NSString *name,BOOL fallback) {
    SEL selector=NSSelectorFromString(name);Method m=object?class_getInstanceMethod([object class],selector):NULL;
    if(!m||method_getNumberOfArguments(m)!=2)return fallback;
    char *type=method_copyReturnType(m);BOOL valid=type&&(!strcmp(type,"B")||!strcmp(type,"c"));free(type);
    return valid?((BOOL(*)(id,SEL))objc_msgSend)(object,selector):fallback;
}
static UIImage *KWThumbnail(UIButton *button) {
    for(UIView *v in button.subviews)if([v isKindOfClass:UIImageView.class]&&((UIImageView *)v).image)
        return ((UIImageView *)v).image;
    return [button imageForState:UIControlStateNormal];
}
@interface KWCarousel : UIView <UIGestureRecognizerDelegate>
@property(nonatomic,weak) UIView *navigation;
@property(nonatomic,weak) UIViewController *controller;
@property(nonatomic,strong) NSArray<UIButton *> *buttons;
@property(nonatomic,weak) UIButton *save;
@property(nonatomic,strong) UIView *canvas;
@property(nonatomic,strong) NSArray<UIImageView *> *pages;
@property(nonatomic,strong) UIImageView *leftPeek;
@property(nonatomic,strong) UIImageView *rightPeek;
@property(nonatomic,strong) UIView *handle;
@property(nonatomic,strong) UIPanGestureRecognizer *pan;
@property(nonatomic) CGFloat position;
@property(nonatomic) NSInteger logical;
@property(nonatomic) NSInteger startLogical;
@property(nonatomic) BOOL transitioning;
@property(nonatomic) BOOL gestureActive;
@property(nonatomic) BOOL layingOut;
- (instancetype)initWithButtons:(NSArray<UIButton *> *)buttons;
- (void)sync;
- (void)choose:(NSInteger)logical animated:(BOOL)animated;
@end
@implementation KWCarousel
- (instancetype)initWithButtons:(NSArray<UIButton *> *)buttons {
    if((self=[super initWithFrame:CGRectZero])) {
        self.tag=KW_CAROUSEL;self.buttons=buttons;self.clipsToBounds=YES;
        self.backgroundColor=[UIColor colorWithRed:.004 green:.02 blue:.035 alpha:.95];
        self.layer.cornerRadius=12;self.layer.borderWidth=.75;
        self.layer.borderColor=[UIColor colorWithRed:0 green:.78 blue:1 alpha:.85].CGColor;
        self.canvas=UIView.new;self.canvas.userInteractionEnabled=NO;[self addSubview:self.canvas];
        UIImage *none=[UIImage systemImageNamed:@"nosign"];
        NSMutableArray *actual=[NSMutableArray arrayWithObject:KWThumbnail(buttons[0])];
        for(NSInteger option=3;option<=KWMaxOption;option++)[actual addObject:KWNewImage(option)];
        [actual addObject:none];
        NSMutableArray *images=[NSMutableArray arrayWithObject:none];[images addObjectsFromArray:actual];[images addObject:actual[0]];
        NSMutableArray *views=NSMutableArray.new;
        for(UIImage *image in images) {
            UIImageView *v=[[UIImageView alloc] initWithImage:image];v.contentMode=UIViewContentModeScaleAspectFit;
            v.userInteractionEnabled=NO;v.tintColor=[UIColor colorWithWhite:.64 alpha:.75];
            [self.canvas addSubview:v];[views addObject:v];
        }
        self.pages=views;
        self.leftPeek=UIImageView.new;self.rightPeek=UIImageView.new;
        for(UIImageView *v in @[self.leftPeek,self.rightPeek]) {
            v.contentMode=UIViewContentModeScaleAspectFill;v.clipsToBounds=YES;v.alpha=.16;
            v.tintColor=[UIColor colorWithWhite:.5 alpha:.3];v.userInteractionEnabled=NO;[self addSubview:v];
        }
        self.handle=UIView.new;self.handle.tag=KW_HANDLE;self.handle.userInteractionEnabled=NO;
        self.handle.backgroundColor=[UIColor colorWithWhite:.80 alpha:.28];self.handle.layer.cornerRadius=.75;
        self.pan=[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
        self.pan.maximumNumberOfTouches=1;self.pan.delegate=self;[self addGestureRecognizer:self.pan];
        UITapGestureRecognizer *tap=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)];
        [tap requireGestureRecognizerToFail:self.pan];[self addGestureRecognizer:tap];
        self.isAccessibilityElement=YES;self.accessibilityLabel=@"Selección de arma";
        self.accessibilityTraits=UIAccessibilityTraitAdjustable;self.logical=0;self.position=1;
    }return self;
}
- (BOOL)canChoose {
    return self.window&&self.navigation.window&&self.controller.viewIfLoaded.window&&
        KWFAllowed()&&!KWUpdateBlocked()&&!KWFlag(self.controller,@"isProcessing",YES)&&self.save.enabled&&self.save.userInteractionEnabled&&
        self.buttons[0].enabled&&self.buttons[1].enabled&&KWManager()!=nil;
}
- (NSInteger)current {
    id manager=KWManager();
    if(![manager respondsToSelector:NSSelectorFromString(@"selectedWeaponIndex")])return -1;
    NSInteger index=((NSInteger(*)(id,SEL))objc_msgSend)(manager,NSSelectorFromString(@"selectedWeaponIndex"));
    if(!KWFlag(manager,@"armaSelected",NO))return KWCount;
    return KWLogical(index);
}
- (void)setPosition:(CGFloat)p {_position=p;[self arrange];}
- (void)arrange {
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height;if(w<=0||h<=0||self.layingOut)return;
    self.layingOut=YES;self.canvas.frame=CGRectMake(-self.position*w,0,(KWCount+3)*w,h);
    BOOL still=UIAccessibilityIsReduceMotionEnabled();
    for(NSInteger i=0;i<KWCount+3;i++) {
        UIImageView *v=self.pages[i];v.layer.transform=CATransform3DIdentity;
        BOOL none=(i==0||i==KWCount+1);CGFloat iw=none?22:w-16,ih=none?22:h-12;
        v.bounds=CGRectMake(0,0,iw,ih);v.center=CGPointMake(i*w+w/2,h/2);
        CGFloat distance=MAX(-1,MIN(1,i-self.position));
        if(!still){CATransform3D t=CATransform3DIdentity;t.m34=-1.0/800;t=CATransform3DRotate(t,distance*.085,0,1,0);v.layer.transform=t;}
        v.alpha=1-fabs(distance)*.10;
    }
    self.leftPeek.frame=CGRectMake(0,7,3,MAX(0,h-14));
    self.rightPeek.frame=CGRectMake(w-3,7,3,MAX(0,h-14));
    NSInteger index=MAX(0,MIN(KWCount,self.logical));NSMutableArray *real=[NSMutableArray arrayWithObject:KWThumbnail(self.buttons[0])];
    for(NSInteger option=3;option<=KWMaxOption;option++)[real addObject:KWNewImage(option)];[real addObject:[UIImage systemImageNamed:@"nosign"]];
    self.leftPeek.image=real[(index+KWCount)%(KWCount+1)];self.rightPeek.image=real[(index+1)%(KWCount+1)];
    self.layingOut=NO;
}
- (void)layoutSubviews {[super layoutSubviews];[self arrange];}
- (void)sync {
    NSInteger current=[self current];
    self.userInteractionEnabled=[self canChoose]&&current>=0;
    if(self.transitioning||current<0)return;
    self.logical=current;self.position=current+1;
    UILabel *blocked=(id)[self viewWithTag:0x4b57464c];
    if(!blocked){blocked=[[UILabel alloc]initWithFrame:self.bounds];blocked.tag=0x4b57464c;blocked.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;blocked.backgroundColor=[UIColor colorWithWhite:0 alpha:.85];blocked.textColor=UIColor.systemCyanColor;blocked.font=[UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];blocked.textAlignment=NSTextAlignmentCenter;blocked.numberOfLines=2;blocked.text=@"Armas\ndeshabilitadas";[self addSubview:blocked];}
    blocked.hidden=KWFAllowed();if(!blocked.hidden)[self bringSubviewToFront:blocked];
    self.accessibilityValue=!KWFAllowed()?@"Armas deshabilitadas":current==KWCount?@"Sin arma":KWName(KWOption(current));
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if(g==self.pan){CGPoint v=[self.pan velocityInView:self];return [self canChoose]&&!self.transitioning&&fabs(v.x)>fabs(v.y)*1.15;}
    return [self canChoose]&&!self.transitioning;
}
- (BOOL)commit:(NSInteger)target {
    if(target<0||target>KWCount||![self canChoose])return NO;
    NSInteger before=[self current];if(before<0)return NO;if(before==target)return YES;
    if(target==0) {
        // Same button, same target, same action/tag: no replacement engine path.
        [self.buttons[0] sendActionsForControlEvents:UIControlEventTouchUpInside];
    } else if(target<KWCount) {
        id manager=KWManager();SEL set=NSSelectorFromString(@"setSelectedWeaponIndex:"),arma=NSSelectorFromString(@"setArmaSelected:"),refresh=NSSelectorFromString(@"updateSelectionUI");
        if(!KWNewHooksReady||![manager respondsToSelector:set]||![manager respondsToSelector:arma]||![self.controller respondsToSelector:refresh])return NO;
        ((void(*)(id,SEL,NSInteger))objc_msgSend)(manager,set,KWOption(target));
        ((void(*)(id,SEL,BOOL))objc_msgSend)(manager,arma,YES);
        ((void(*)(id,SEL))objc_msgSend)(self.controller,refresh);
    } else {
        // Reuse the original guarded ON/OFF action only when already selected.
        UIButton *proxy=[UIButton buttonWithType:UIButtonTypeCustom];proxy.tag=KW_TOGGLE;
        ((void(*)(id,SEL,id))objc_msgSend)(self.navigation,NSSelectorFromString(@"ffStage5Action:"),proxy);
    }
    return [self current]==target;
}
- (void)finishAt:(CGFloat)position logical:(NSInteger)logical animated:(BOOL)animated {
    self.transitioning=YES;self.logical=logical;
    void(^change)(void)=^{self.position=position;};
    void(^finish)(BOOL)=^(BOOL done){self.transitioning=NO;[self sync];};
    if(animated&&[UIView areAnimationsEnabled]&&!UIAccessibilityIsReduceMotionEnabled())
        [UIView animateWithDuration:.22 delay:0 options:UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionCurveEaseOut animations:change completion:finish];
    else {change();finish(YES);}
}
- (void)choose:(NSInteger)logical animated:(BOOL)animated {
    if(self.transitioning||![self canChoose])return;
    self.transitioning=YES;BOOL applied=[self commit:logical];
    NSInteger actual=[self current];if(actual<0)actual=self.logical;
    self.transitioning=NO;[self finishAt:actual+1 logical:actual animated:animated];
    if(!applied)UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,@"No se pudo cambiar la selección. Espera a que termine la operación.");
}
- (void)panned:(UIPanGestureRecognizer *)pan {
    if(pan.state==UIGestureRecognizerStateBegan) {
        if(![self canChoose]||self.transitioning)return;
        self.startLogical=[self current];if(self.startLogical<0)return;self.transitioning=YES;self.gestureActive=YES;
    }
    if(!self.gestureActive)return;
    CGPoint t=[pan translationInView:self];CGFloat w=self.bounds.size.width;
    if(pan.state==UIGestureRecognizerStateChanged&&w>0) {
        self.position=self.startLogical+1+MAX(-.95,MIN(.95,-t.x/w));return;
    }
    if(pan.state!=UIGestureRecognizerStateEnded&&pan.state!=UIGestureRecognizerStateCancelled&&pan.state!=UIGestureRecognizerStateFailed)return;
    NSInteger step=0;CGFloat velocity=[pan velocityInView:self].x;
    if(pan.state==UIGestureRecognizerStateEnded&&w>0) {
        if(t.x < -w*.22 || velocity < -200)step=1;
        else if(t.x>w*.22||velocity>200)step=-1;
    }
    NSInteger target=(self.startLogical+step+KWCount+1)%(KWCount+1);
    self.gestureActive=NO;
    BOOL applied=step==0||[self commit:target];NSInteger actual=[self current];
    if(actual<0)actual=self.startLogical;
    CGFloat physical=applied?self.startLogical+1+step:actual+1;
    [self finishAt:physical logical:actual animated:YES];
}
- (void)tapped:(id)sender {[self choose:self.logical animated:NO];}
- (void)accessibilityIncrement {[self choose:(self.logical+1)%(KWCount+1) animated:YES];}
- (void)accessibilityDecrement {[self choose:(self.logical+KWCount)%(KWCount+1) animated:YES];}
@end

static void KWUpdate(UIView *host) {
    if(!NSThread.isMainThread||!host.window)return;
    KWCarousel *control=objc_getAssociatedObject(host,KWControlKey);if(!control)return;
    UIView *panel=control.superview;UIButton *save=control.save;if(!panel||!save||save.superview!=panel)return;
    CGFloat w=panel.bounds.size.width,h=panel.bounds.size.height;
    if(w<210||h<320)return;
    // Weapon stays 114x52 points, matching the existing control exactly.
    CGRect frame=CGRectMake(w-122,h-139,114,52);
    if(!CGRectEqualToRect(control.frame,frame))control.frame=frame;
    control.buttons[0].hidden=YES;control.buttons[1].hidden=YES;
    control.handle.frame=CGRectMake(CGRectGetMidX(frame)-9,CGRectGetMaxY(frame)+10,18,1.5);
    CGRect sf=CGRectMake(w-68,h-48,64,44);if(!CGRectEqualToRect(save.frame,sf))save.frame=sf;
    // Preserve the original 44-point hit area, busy/checkmark/title and action.
    save.backgroundColor=UIColor.clearColor;save.layer.borderWidth=0;save.layer.shadowOpacity=0;
    for(CALayer *layer in save.layer.sublayers)if([layer isKindOfClass:CAGradientLayer.class])layer.hidden=YES;
    UIView *skin=[save viewWithTag:KW_SAVE_SKIN];
    if(!skin){skin=UIView.new;skin.tag=KW_SAVE_SKIN;skin.userInteractionEnabled=NO;skin.backgroundColor=[UIColor colorWithRed:.003 green:.015 blue:.025 alpha:.94];skin.layer.cornerRadius=13;skin.layer.borderWidth=.65;skin.layer.borderColor=[UIColor colorWithRed:1 green:.14 blue:.20 alpha:.85].CGColor;[save insertSubview:skin atIndex:0];}
    skin.frame=CGRectMake(2,9,60,26);
    UIView *icon=[save viewWithTag:KW_ICON];icon.frame=CGRectMake(23,13,18,18);
    [control sync];[panel bringSubviewToFront:control];[panel bringSubviewToFront:control.handle];[panel bringSubviewToFront:save];
}
static void KWInstall(UIView *host,UIView *navigation,UIViewController *controller) {
    if(!NSThread.isMainThread||!host.window||!navigation||!controller)return;
    if(!KWHookWeapons())return;
    for(NSInteger option=3;option<=KWMaxOption;option++)if(!KWNewImage(option))return;
    KWCarousel *old=objc_getAssociatedObject(host,KWControlKey);
    UIButton *one=(id)[host viewWithTag:KW_WEAPON1],*two=(id)[host viewWithTag:KW_WEAPON2],*save=(id)[host viewWithTag:KW_SAVE];
    if(old&&old.buttons[0]==one&&old.buttons[1]==two&&old.save==save){KWUpdate(host);return;}
    if(old){[old.handle removeFromSuperview];[old removeFromSuperview];objc_setAssociatedObject(host,KWControlKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
    Class navClass=NSClassFromString(@"FFAssets34Stage5Navigation");
    if(!navClass||![navigation isKindOfClass:navClass]||![one isKindOfClass:UIButton.class]||![two isKindOfClass:UIButton.class]||![save isKindOfClass:UIButton.class]||one.superview!=two.superview||save.superview!=one.superview)return;
    if([host viewWithTag:0x46535A32])return; // Do not silently hide a third legacy option.
    for(UIButton *b in @[one,two,save])if(![[b actionsForTarget:navigation forControlEvent:UIControlEventTouchUpInside] containsObject:@"ffStage5Action:"])return;
    if(!KWThumbnail(one)||!KWThumbnail(two)||!KWManager()||controller.isBeingDismissed)return;
    KWCarousel *control=[[KWCarousel alloc] initWithButtons:@[one,two]];
    control.navigation=navigation;control.controller=controller;control.save=save;
    [one.superview addSubview:control];[one.superview addSubview:control.handle];
    objc_setAssociatedObject(host,KWControlKey,control,OBJC_ASSOCIATION_RETAIN_NONATOMIC);KWUpdate(host);
}
