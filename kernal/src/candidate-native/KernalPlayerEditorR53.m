#import <UIKit/UIKit.h>
#import <objc/runtime.h>
static const void *KIDHandlerKey=&KIDHandlerKey;
static id(*KIDOriginalAction)(id,SEL,NSString *,UIAlertActionStyle,void(^)(UIAlertAction *));
static void(*KIDOriginalPresent)(id,SEL,UIViewController *,BOOL,void(^)(void));
static BOOL KIDValid(NSString *value){return [value isKindOfClass:NSString.class]&&value.length<=20&&[value rangeOfString:@"^[1-9][0-9]{0,19}$"options:NSRegularExpressionSearch].location!=NSNotFound;}
static id KIDAction(id cls,SEL selector,NSString *title,UIAlertActionStyle style,void(^handler)(UIAlertAction *)){
    id action=KIDOriginalAction(cls,selector,title,style,handler);
    if(handler&&([title isEqual:@"Usar Player ID"]||([title isEqual:@"Cancelar"]&&style==UIAlertActionStyleCancel)))objc_setAssociatedObject(action,KIDHandlerKey,handler,OBJC_ASSOCIATION_COPY_NONATOMIC);
    return action;
}
@interface KIDEditor:UIViewController<UITextFieldDelegate>
@property(nonatomic,strong)UIAlertController *original;
@property(nonatomic,strong)UIAlertAction *confirm;
@property(nonatomic,strong)UITextField *field;
@property(nonatomic,strong)UILabel *hint;
@property(nonatomic,strong)UIButton *save,*cancelButton,*pasteButton;
@property(nonatomic,strong)UIView *card;
@property(nonatomic)BOOL consumed,fixture;
@end
@implementation KIDEditor
-(instancetype)init{if((self=[super init])){self.modalPresentationStyle=UIModalPresentationOverFullScreen;self.modalTransitionStyle=UIModalTransitionStyleCrossDissolve;}return self;}
-(UILabel *)label:(NSString *)value size:(CGFloat)size weight:(UIFontWeight)weight color:(UIColor *)color{
    UILabel *label=UILabel.new;label.text=value;label.textColor=color;label.font=[UIFont systemFontOfSize:size weight:weight];label.numberOfLines=0;return label;
}
-(UIButton *)button:(NSString *)title primary:(BOOL)primary action:(SEL)action{
    UIButtonConfiguration *cfg=primary?UIButtonConfiguration.filledButtonConfiguration:UIButtonConfiguration.tintedButtonConfiguration;
    cfg.title=title;cfg.cornerStyle=UIButtonConfigurationCornerStyleLarge;cfg.baseBackgroundColor=primary?[UIColor colorWithRed:0 green:.75 blue:.9 alpha:1]:[UIColor colorWithRed:.08 green:.16 blue:.2 alpha:1];cfg.baseForegroundColor=primary?[UIColor colorWithWhite:.025 alpha:1]:[UIColor colorWithWhite:.85 alpha:1];
    cfg.contentInsets=NSDirectionalEdgeInsetsMake(15,18,15,18);UIButton *button=[UIButton buttonWithConfiguration:cfg primaryAction:nil];button.titleLabel.font=[UIFont systemFontOfSize:16 weight:UIFontWeightBold];[button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];return button;
}
-(void)loadView{
    self.view=UIView.new;self.view.backgroundColor=[UIColor colorWithWhite:0 alpha:.62];
    UIVisualEffectView *blur=[[UIVisualEffectView alloc]initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];blur.frame=self.view.bounds;blur.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;blur.userInteractionEnabled=NO;[self.view addSubview:blur];
    UIScrollView *scroll=UIScrollView.new;scroll.translatesAutoresizingMaskIntoConstraints=NO;scroll.alwaysBounceVertical=NO;scroll.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;scroll.keyboardDismissMode=UIScrollViewKeyboardDismissModeInteractive;[self.view addSubview:scroll];
    [NSLayoutConstraint activateConstraints:@[[scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],[scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],[scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],[scroll.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor]]];
    UIView *content=UIView.new;content.translatesAutoresizingMaskIntoConstraints=NO;[scroll addSubview:content];
    NSLayoutConstraint *height=[content.heightAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.heightAnchor];height.priority=UILayoutPriorityDefaultLow;
    [NSLayoutConstraint activateConstraints:@[[content.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],[content.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],[content.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor],[content.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],[content.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],height]];
    self.card=UIView.new;self.card.translatesAutoresizingMaskIntoConstraints=NO;self.card.backgroundColor=[UIColor colorWithRed:.018 green:.055 blue:.073 alpha:.98];self.card.layer.cornerRadius=26;self.card.layer.borderWidth=1;self.card.layer.borderColor=[UIColor colorWithRed:0 green:.66 blue:.8 alpha:.35].CGColor;self.card.layer.shadowColor=UIColor.blackColor.CGColor;self.card.layer.shadowOpacity=.35;self.card.layer.shadowRadius=25;self.card.layer.shadowOffset=CGSizeMake(0,14);[content addSubview:self.card];
    NSLayoutConstraint *center=[self.card.centerYAnchor constraintEqualToAnchor:content.centerYAnchor];center.priority=750;
    [NSLayoutConstraint activateConstraints:@[[self.card.centerXAnchor constraintEqualToAnchor:content.centerXAnchor],[self.card.widthAnchor constraintLessThanOrEqualToConstant:430],[self.card.leadingAnchor constraintGreaterThanOrEqualToAnchor:content.leadingAnchor constant:18],[self.card.trailingAnchor constraintLessThanOrEqualToAnchor:content.trailingAnchor constant:-18],[self.card.topAnchor constraintGreaterThanOrEqualToAnchor:content.topAnchor constant:18],[self.card.bottomAnchor constraintLessThanOrEqualToAnchor:content.bottomAnchor constant:-18],center]];
    NSLayoutConstraint *width=[self.card.widthAnchor constraintEqualToAnchor:content.widthAnchor constant:-36];width.priority=999;width.active=YES;
    UIColor *cyan=[UIColor colorWithRed:0 green:.82 blue:.94 alpha:1],*muted=[UIColor colorWithRed:.58 green:.69 blue:.75 alpha:1];
    UIImageView *icon=[[UIImageView alloc]initWithImage:[UIImage systemImageNamed:@"person.crop.circle.badge.checkmark"]];icon.tintColor=cyan;icon.contentMode=UIViewContentModeScaleAspectFit;[icon.widthAnchor constraintEqualToConstant:42].active=YES;[icon.heightAnchor constraintEqualToConstant:42].active=YES;
    UIStackView *titles=[[UIStackView alloc]initWithArrangedSubviews:@[[self label:@"FREE FIRE"size:11 weight:UIFontWeightBold color:cyan],[self label:@"Cambiar jugador"size:27 weight:UIFontWeightBold color:UIColor.whiteColor]]];titles.axis=UILayoutConstraintAxisVertical;titles.spacing=5;
    UIStackView *header=[[UIStackView alloc]initWithArrangedSubviews:@[icon,titles]];header.spacing=12;header.alignment=UIStackViewAlignmentCenter;
    UILabel *description=[self label:@"Consulta tu perfil, ropa y estadísticas con el ID de tu cuenta."size:14 weight:UIFontWeightRegular color:muted];
    UILabel *caption=[self label:@"ID del jugador"size:13 weight:UIFontWeightSemibold color:[UIColor colorWithWhite:.9 alpha:1]];
    self.field=UITextField.new;self.field.text=self.original.textFields.firstObject.text?:@"";self.field.textColor=UIColor.whiteColor;self.field.font=[UIFont monospacedDigitSystemFontOfSize:23 weight:UIFontWeightSemibold];self.field.keyboardType=UIKeyboardTypeNumberPad;self.field.autocorrectionType=UITextAutocorrectionTypeNo;self.field.spellCheckingType=UITextSpellCheckingTypeNo;self.field.smartInsertDeleteType=UITextSmartInsertDeleteTypeNo;self.field.delegate=self;self.field.placeholder=@"Escribe tu Player ID";self.field.accessibilityLabel=@"ID del jugador de Free Fire";self.field.clearButtonMode=UITextFieldViewModeWhileEditing;
    UIView *padding=[[UIView alloc]initWithFrame:CGRectMake(0,0,15,1)];self.field.leftView=padding;self.field.leftViewMode=UITextFieldViewModeAlways;self.field.backgroundColor=[UIColor colorWithRed:.035 green:.095 blue:.12 alpha:1];self.field.layer.cornerRadius=15;self.field.layer.borderWidth=1;self.field.layer.borderColor=[cyan colorWithAlphaComponent:.4].CGColor;[self.field.heightAnchor constraintEqualToConstant:60].active=YES;[self.field addTarget:self action:@selector(changed)forControlEvents:UIControlEventEditingChanged];
    self.field.adjustsFontSizeToFitWidth=YES;self.field.minimumFontSize=15;[self.field setContentCompressionResistancePriority:249 forAxis:UILayoutConstraintAxisHorizontal];
    self.pasteButton=[self button:@"Pegar"primary:NO action:@selector(pasteID)];self.pasteButton.accessibilityLabel=@"Pegar ID del jugador";
    UIStackView *input=[[UIStackView alloc]initWithArrangedSubviews:@[self.field,self.pasteButton]];input.spacing=8;[self.pasteButton.widthAnchor constraintEqualToConstant:92].active=YES;
    self.hint=[self label:@"Solo números. Puedes copiar el ID desde tu perfil del juego."size:12 weight:UIFontWeightRegular color:muted];self.hint.accessibilityTraits|=UIAccessibilityTraitUpdatesFrequently;
    self.save=[self button:@"Usar este ID"primary:YES action:@selector(submit)];self.cancelButton=[self button:@"Cancelar"primary:NO action:@selector(cancel)];
    UIStackView *actions=[[UIStackView alloc]initWithArrangedSubviews:@[self.cancelButton,self.save]];actions.spacing=10;[self.cancelButton.widthAnchor constraintEqualToAnchor:self.save.widthAnchor multiplier:.7].active=YES;
    UIStackView *stack=[[UIStackView alloc]initWithArrangedSubviews:@[header,description,caption,input,self.hint,actions]];stack.axis=UILayoutConstraintAxisVertical;stack.spacing=16;stack.translatesAutoresizingMaskIntoConstraints=NO;[self.card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[[stack.leadingAnchor constraintEqualToAnchor:self.card.leadingAnchor constant:22],[stack.trailingAnchor constraintEqualToAnchor:self.card.trailingAnchor constant:-22],[stack.topAnchor constraintEqualToAnchor:self.card.topAnchor constant:24],[stack.bottomAnchor constraintEqualToAnchor:self.card.bottomAnchor constant:-24]]];
    UIToolbar *toolbar=UIToolbar.new;toolbar.items=@[[[UIBarButtonItem alloc]initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil],[[UIBarButtonItem alloc]initWithTitle:@"Listo"style:UIBarButtonItemStyleDone target:self action:@selector(endEditing)]];[toolbar sizeToFit];self.field.inputAccessoryView=toolbar;
    [self changed];
}
-(void)viewDidAppear:(BOOL)animated{[super viewDidAppear:animated];if(!self.fixture&&!KernalAppUpdateAccessBlocked()){[self.field becomeFirstResponder];[self.field selectAll:nil];}}
-(void)changed{
    NSString *value=[self.field.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    BOOL same=[value isEqual:[NSUserDefaults.standardUserDefaults stringForKey:@"FFAssets53.ActiveUID"]];
    self.save.enabled=!self.consumed&&KIDValid(value)&&!same&&!KernalAppUpdateAccessBlocked();
    self.hint.text=same?@"Este es el jugador que ya tienes seleccionado.":value.length&&!KIDValid(value)?@"Revisa el ID: debe contener únicamente números.":@"Solo números. Puedes copiar el ID desde tu perfil del juego.";
    self.hint.textColor=value.length&&!KIDValid(value)?[UIColor colorWithRed:1 green:.52 blue:.42 alpha:1]:[UIColor colorWithRed:.58 green:.69 blue:.75 alpha:1];
}
-(void)pasteID{KDGEvent(@"ui.control",@"info",@{@"method":@"pasteID",@"screen":@"KIDEditor",@"field":@"player_id"});if(self.consumed||KernalAppUpdateAccessBlocked())return;NSString *value=UIPasteboard.generalPasteboard.string;if(value.length<=80){self.field.text=[value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];[self changed];}}
-(void)endEditing{[self.view endEditing:YES];}
-(BOOL)textField:(UITextField *)field shouldChangeCharactersInRange:(NSRange)range replacementString:(NSString *)text{return range.location<=field.text.length&&range.length<=field.text.length-range.location&&field.text.length-range.length+text.length<=80;}
-(void)submit{
    [self changed];KDGEvent(@"ui.control",@"info",@{@"method":@"submit",@"screen":@"KIDEditor",@"available":@(self.save.enabled?1:0),@"cause_code":self.save.enabled?@"NONE":@"INPUT_INVALID"});if(!self.save.enabled)return;
    void(^handler)(UIAlertAction *)=objc_getAssociatedObject(self.confirm,KIDHandlerKey);if(!handler)return;
    self.consumed=YES;self.save.enabled=NO;self.cancelButton.enabled=NO;[self.view endEditing:YES];
    self.original.textFields.firstObject.text=[self.field.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    UIAlertAction *action=self.confirm;UIAlertController *original=self.original;
    [self dismissViewControllerAnimated:YES completion:^{if(original.textFields.count==1&&!KernalAppUpdateAccessBlocked())handler(action);}];
}
-(void)cancel{KDGEvent(@"ui.control",@"info",@{@"method":@"cancel",@"screen":@"KIDEditor",@"outcome":@"cancelled"});if(self.consumed)return;self.consumed=YES;[self.view endEditing:YES];UIAlertController *original=self.original;UIAlertAction *cancel=nil;for(UIAlertAction *action in original.actions)if(action.style==UIAlertActionStyleCancel)cancel=action;void(^handler)(UIAlertAction *)=cancel?objc_getAssociatedObject(cancel,KIDHandlerKey):nil;[self dismissViewControllerAnimated:YES completion:^{if(handler&&original.actions.count)handler(cancel);}];}
@end
static void KIDPresent(id host,SEL selector,UIViewController *controller,BOOL animated,void(^completion)(void)){
    if([controller isKindOfClass:UIAlertController.class]){
        UIAlertController *alert=(id)controller;
        if([alert.title isEqual:@"Cambiar Player ID"]&&alert.textFields.count==1&&!KernalAppUpdateAccessBlocked()){
            UIAlertAction *confirm=nil;for(UIAlertAction *action in alert.actions)if([action.title isEqual:@"Usar Player ID"]&&objc_getAssociatedObject(action,KIDHandlerKey))confirm=action;
            if(confirm){KIDEditor *editor=KIDEditor.new;editor.original=alert;editor.confirm=confirm;KIDOriginalPresent(host,selector,editor,animated,completion);return;}
        }
    }
    KIDOriginalPresent(host,selector,controller,animated,completion);
}
static void KIDInstall(void){
    static dispatch_once_t once;dispatch_once(&once,^{
        Method action=class_getClassMethod(UIAlertAction.class,@selector(actionWithTitle:style:handler:));Method present=class_getInstanceMethod(UIViewController.class,@selector(presentViewController:animated:completion:));
        if(!action||!present)return;
        KIDOriginalAction=(void *)method_setImplementation(action,(IMP)KIDAction);
        KIDOriginalPresent=(void *)method_setImplementation(present,(IMP)KIDPresent);
    });
}
