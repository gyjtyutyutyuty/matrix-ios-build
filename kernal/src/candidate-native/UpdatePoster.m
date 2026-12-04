#import <UIKit/UIKit.h>
@interface KUUpdateButton:UIButton
@property(nonatomic,strong)CAGradientLayer *shine;
@end
@implementation KUUpdateButton
-(instancetype)initWithFrame:(CGRect)frame{
    if(!(self=[super initWithFrame:frame]))return nil;
    self.shine=CAGradientLayer.layer;self.shine.colors=@[(id)[UIColor colorWithRed:.08 green:.8 blue:1 alpha:1].CGColor,(id)[UIColor colorWithRed:.02 green:.25 blue:.92 alpha:1].CGColor];self.shine.startPoint=CGPointMake(.15,0);self.shine.endPoint=CGPointMake(.8,1);[self.layer insertSublayer:self.shine atIndex:0];
    self.layer.cornerRadius=25;self.layer.borderWidth=1.3;self.layer.borderColor=[UIColor colorWithRed:.55 green:.91 blue:1 alpha:1].CGColor;
    self.layer.shadowColor=UIColor.cyanColor.CGColor;self.layer.shadowRadius=15;self.layer.shadowOpacity=.65;self.layer.shadowOffset=CGSizeZero;
    [self setTitle:@"Actualizar"forState:UIControlStateNormal];[self setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];self.titleLabel.font=[UIFont systemFontOfSize:22 weight:UIFontWeightBold];
    [self setImage:[[UIImage systemImageNamed:@"arrow.down.to.line"]imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]forState:UIControlStateNormal];self.tintColor=UIColor.whiteColor;self.imageEdgeInsets=UIEdgeInsetsMake(0,-12,0,12);
    self.accessibilityHint=@"Prepara la actualización y abre el instalador de iOS.";return self;
}
-(void)layoutSubviews{[super layoutSubviews];self.shine.frame=self.bounds;self.shine.cornerRadius=self.layer.cornerRadius;}
-(void)setEnabled:(BOOL)enabled{[super setEnabled:enabled];self.alpha=enabled?1:.6;}
@end
@interface KUUpdatePoster:UIView
@property(nonatomic,strong)UIView *card;
@property(nonatomic,strong)UILabel *heading;
@property(nonatomic,strong)UILabel *detail;
@property(nonatomic,strong)UILabel *status;
@property(nonatomic,strong)KUUpdateButton *update;
@property(nonatomic,copy)void(^onUpdate)(void);

@property(nonatomic,strong)CAGradientLayer *sky;
@property(nonatomic,strong)CAShapeLayer *horizon;
@property(nonatomic,strong)UIImageView *backgroundImageView;
-(void)showTitle:(NSString *)title message:(NSString *)message status:(NSString *)status busy:(BOOL)busy;
@end
@implementation KUUpdatePoster
-(instancetype)initWithFrame:(CGRect)frame{
    if(!(self=[super initWithFrame:frame]))return nil;self.backgroundColor=[UIColor colorWithWhite:0 alpha:.64];self.accessibilityViewIsModal=YES;
    self.backgroundImageView=[[UIImageView alloc]initWithFrame:self.bounds];self.backgroundImageView.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;self.backgroundImageView.contentMode=UIViewContentModeScaleAspectFill;self.backgroundImageView.clipsToBounds=YES;[self addSubview:self.backgroundImageView];
    UIVisualEffectView *blur=[[UIVisualEffectView alloc]initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];blur.frame=self.bounds;blur.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;blur.userInteractionEnabled=NO;[self addSubview:blur];
    UIScrollView *scroll=UIScrollView.new;scroll.translatesAutoresizingMaskIntoConstraints=NO;scroll.alwaysBounceVertical=NO;scroll.showsVerticalScrollIndicator=NO;[self addSubview:scroll];
    UIView *holder=UIView.new;holder.translatesAutoresizingMaskIntoConstraints=NO;[scroll addSubview:holder];
    self.card=UIView.new;self.card.translatesAutoresizingMaskIntoConstraints=NO;self.card.layer.cornerRadius=30;self.card.layer.borderWidth=1.3;self.card.layer.borderColor=[UIColor colorWithRed:.4 green:.74 blue:1 alpha:.9].CGColor;self.card.clipsToBounds=YES;[holder addSubview:self.card];
    self.sky=CAGradientLayer.layer;self.sky.colors=@[(id)[UIColor colorWithRed:.025 green:.055 blue:.17 alpha:.98].CGColor,(id)[UIColor colorWithRed:.04 green:.12 blue:.27 alpha:.98].CGColor,(id)[UIColor colorWithRed:.13 green:.08 blue:.26 alpha:.98].CGColor];self.sky.startPoint=CGPointMake(0,0);self.sky.endPoint=CGPointMake(1,1);[self.card.layer addSublayer:self.sky];
    self.horizon=CAShapeLayer.layer;self.horizon.fillColor=UIColor.clearColor.CGColor;self.horizon.strokeColor=[UIColor colorWithRed:.3 green:.72 blue:1 alpha:.8].CGColor;self.horizon.lineWidth=1.2;self.horizon.shadowColor=UIColor.cyanColor.CGColor;self.horizon.shadowOpacity=1;self.horizon.shadowRadius=20;[self.card.layer addSublayer:self.horizon];
    UIImageView *apple=[[UIImageView alloc]initWithImage:[UIImage systemImageNamed:@"apple.logo"]];apple.tintColor=[UIColor colorWithRed:.68 green:.86 blue:1 alpha:1];apple.contentMode=UIViewContentModeScaleAspectFit;[apple.heightAnchor constraintEqualToConstant:64].active=YES;
    UILabel *brand=UILabel.new;brand.text=@"KERNAL iOS";brand.font=[UIFont systemFontOfSize:14 weight:UIFontWeightBold];brand.textColor=UIColor.cyanColor;brand.textAlignment=NSTextAlignmentCenter;
    self.heading=UILabel.new;self.heading.text=@"Nueva\nActualización";self.heading.numberOfLines=2;self.heading.font=[UIFont systemFontOfSize:36 weight:UIFontWeightHeavy];self.heading.textAlignment=NSTextAlignmentCenter;self.heading.textColor=[UIColor colorWithRed:.63 green:.83 blue:1 alpha:1];self.heading.adjustsFontSizeToFitWidth=YES;self.heading.minimumScaleFactor=.75;
    self.detail=UILabel.new;self.detail.numberOfLines=0;self.detail.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];self.detail.adjustsFontForContentSizeCategory=YES;self.detail.textColor=[UIColor colorWithRed:.79 green:.84 blue:.94 alpha:1];self.detail.textAlignment=NSTextAlignmentCenter;
    UIStackView *features=[[UIStackView alloc]initWithArrangedSubviews:@[[self feature:@"bolt.fill"text:@"Mejor\nrendimiento"],[self feature:@"shield.lefthalf.filled"text:@"Mayor\nestabilidad"],[self feature:@"star.fill"text:@"Nuevas\nfunciones"]]];features.axis=UILayoutConstraintAxisHorizontal;features.distribution=UIStackViewDistributionFillEqually;features.spacing=8;
    UIView *featureBox=UIView.new;featureBox.backgroundColor=[UIColor colorWithWhite:0 alpha:.15];featureBox.layer.cornerRadius=16;featureBox.layer.borderWidth=.8;featureBox.layer.borderColor=[UIColor colorWithRed:.2 green:.45 blue:.7 alpha:.6].CGColor;features.translatesAutoresizingMaskIntoConstraints=NO;[featureBox addSubview:features];[NSLayoutConstraint activateConstraints:@[[features.topAnchor constraintEqualToAnchor:featureBox.topAnchor constant:12],[features.bottomAnchor constraintEqualToAnchor:featureBox.bottomAnchor constant:-12],[features.leadingAnchor constraintEqualToAnchor:featureBox.leadingAnchor constant:8],[features.trailingAnchor constraintEqualToAnchor:featureBox.trailingAnchor constant:-8]]];
    self.status=UILabel.new;self.status.numberOfLines=0;self.status.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];self.status.textColor=[UIColor colorWithRed:.63 green:.79 blue:.94 alpha:1];self.status.textAlignment=NSTextAlignmentCenter;self.status.adjustsFontForContentSizeCategory=YES;
    self.update=[[KUUpdateButton alloc]initWithFrame:CGRectZero];[self.update.heightAnchor constraintGreaterThanOrEqualToConstant:56].active=YES;[self.update addTarget:self action:@selector(tapped)forControlEvents:UIControlEventTouchUpInside];
    UIStackView *stack=[[UIStackView alloc]initWithArrangedSubviews:@[apple,brand,self.heading,self.detail,featureBox,self.status,self.update]];stack.axis=UILayoutConstraintAxisVertical;stack.spacing=17;stack.translatesAutoresizingMaskIntoConstraints=NO;[self.card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[[scroll.topAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.topAnchor],[scroll.bottomAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.bottomAnchor],[scroll.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],[scroll.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],[holder.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],[holder.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor],[holder.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],[holder.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],[holder.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],[holder.heightAnchor constraintGreaterThanOrEqualToAnchor:scroll.frameLayoutGuide.heightAnchor],[self.card.centerXAnchor constraintEqualToAnchor:holder.centerXAnchor],[self.card.centerYAnchor constraintEqualToAnchor:holder.centerYAnchor],[self.card.leadingAnchor constraintGreaterThanOrEqualToAnchor:holder.leadingAnchor constant:16],[self.card.trailingAnchor constraintLessThanOrEqualToAnchor:holder.trailingAnchor constant:-16],[self.card.topAnchor constraintGreaterThanOrEqualToAnchor:holder.topAnchor constant:18],[self.card.bottomAnchor constraintLessThanOrEqualToAnchor:holder.bottomAnchor constant:-18],[self.card.widthAnchor constraintLessThanOrEqualToConstant:410],[stack.leadingAnchor constraintEqualToAnchor:self.card.leadingAnchor constant:22],[stack.trailingAnchor constraintEqualToAnchor:self.card.trailingAnchor constant:-22],[stack.topAnchor constraintEqualToAnchor:self.card.topAnchor constant:24],[stack.bottomAnchor constraintEqualToAnchor:self.card.bottomAnchor constant:-24]]];
    NSLayoutConstraint *width=[self.card.widthAnchor constraintEqualToAnchor:holder.widthAnchor constant:-32];width.priority=UILayoutPriorityDefaultHigh;width.active=YES;return self;
}
-(UIView *)feature:(NSString *)symbol text:(NSString *)text{
    UIImageView *icon=[[UIImageView alloc]initWithImage:[UIImage systemImageNamed:symbol]];icon.tintColor=[UIColor colorWithRed:.2 green:.7 blue:1 alpha:1];icon.contentMode=UIViewContentModeScaleAspectFit;[icon.heightAnchor constraintEqualToConstant:26].active=YES;
    UILabel *label=UILabel.new;label.text=text;label.numberOfLines=0;label.textColor=[UIColor colorWithRed:.74 green:.82 blue:.94 alpha:1];label.textAlignment=NSTextAlignmentCenter;label.font=[UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
    UIStackView *v=[[UIStackView alloc]initWithArrangedSubviews:@[icon,label]];v.axis=UILayoutConstraintAxisVertical;v.spacing=7;return v;
}
-(void)layoutSubviews{[super layoutSubviews];self.sky.frame=self.card.bounds;CGFloat w=self.card.bounds.size.width;UIBezierPath *arc=UIBezierPath.bezierPath;[arc moveToPoint:CGPointMake(-45,120)];[arc addCurveToPoint:CGPointMake(w+45,120)controlPoint1:CGPointMake(w*.15,25)controlPoint2:CGPointMake(w*.85,25)];self.horizon.path=arc.CGPath;}
-(void)showTitle:(NSString *)title message:(NSString *)message status:(NSString *)status busy:(BOOL)busy{
    NSMutableAttributedString *styled=[[NSMutableAttributedString alloc]initWithString:title attributes:@{NSForegroundColorAttributeName:UIColor.whiteColor}];NSRange accent=[title rangeOfString:@"Actualización"];
    if(accent.location!=NSNotFound)for(NSUInteger i=0;i<accent.length;i++){CGFloat t=(CGFloat)i/MAX(1,accent.length-1);UIColor *color=[UIColor colorWithRed:.05+.5*t green:.72-.47*t blue:1 alpha:1];[styled addAttribute:NSForegroundColorAttributeName value:color range:NSMakeRange(accent.location+i,1)];}
    self.heading.attributedText=styled;self.detail.text=message;self.status.text=status;self.status.hidden=!status.length;self.update.enabled=!busy;
}
-(void)tapped{if(self.onUpdate)self.onUpdate();}
-(BOOL)accessibilityPerformEscape{return NO;}
@end
