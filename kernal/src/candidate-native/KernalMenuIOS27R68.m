// UI-only port of the IOS 27 chat's native account menu.
// No game files, license engine, recovery, tunnel or activation code is changed.
#define KDG_APP_VARIANT @"ios27"
#import "KernalDiagnostics.m"
#import "KernalWeaponControl.m"
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import "KernalLegacyFeedbackR48.m"
#import "KernalDefaults-r28.m"
#import "KernalWeaponsR47.m"
#import "KernalCarousel.m"
#import "KernalGLB-r28.m"
#import "KernalRememberR20.m"
#import "KernalCharacter-r28.m"
#import "KernalLoadingR19.m"
#import "KernalRecargasR29.m"
#import "KernalIOSTabR60.m"
#import "KernalPrivacyR68.m"

static IMP KMOriginalLayout;
static NSString * const KMMenuID = @"kernal.account-menu.v1";

static void KMForward(UIView *navigation, NSInteger tag) {
    SEL action = NSSelectorFromString(@"ffStage5Action:");
    if (!navigation.window || ![navigation respondsToSelector:action]) return;
    UIButton *sender = [UIButton buttonWithType:UIButtonTypeSystem];
    sender.tag = tag;
    ((void (*)(id, SEL, id))objc_msgSend)(navigation, action, sender);
}

static UIViewController *KMPresenter(UIViewController *controller) {
    if (!controller.viewIfLoaded.window) return nil;
    UIViewController *top = controller.view.window.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed)
        top = top.presentedViewController;
    return top.viewIfLoaded.window ? top : nil;
}

static void KMOpenShortcuts(UIViewController *controller) {
    if (!controller.viewIfLoaded.window) return;
    // Let UIKit finish dismissing the native menu. No canOpenURL preflight gate.
    __weak UIViewController *weakController = controller;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(.25 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        UIViewController *host = weakController;
        if (!host.viewIfLoaded.window) return;
        [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"shortcuts://"]
             options:@{} completionHandler:^(BOOL opened) {
            if (opened) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                UIViewController *presenter = KMPresenter(weakController);
                if (!presenter || presenter.presentedViewController || presenter.isBeingDismissed) return;
                UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Abrir Atajos"
                    message:@"No se pudo abrir Atajos automáticamente. Comprueba que la app esté instalada."
                    preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"Cerrar" style:UIAlertActionStyleCancel handler:nil]];
                [alert addAction:[UIAlertAction actionWithTitle:@"Abrir Atajos" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                    [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"shortcuts://"] options:@{} completionHandler:nil];
                }]];
                [presenter presentViewController:alert animated:YES completion:nil];
            });
        }];
    });
}

#import "KernalRoutesR52.m"
#import "KernalRemoteAssetsR80.m"
#import "KernalHoloPolicy71.m"
#import "KernalMandatoryUpdateR52.m"
#import "KernalPlayerEditorR53.m"

static void KMInstall(UIViewController *controller) {
    if (!controller || ![controller isKindOfClass:NSClassFromString(@"MainViewController")]) return;
    UIView *navigation = nil;
    Class navClass = NSClassFromString(@"FFAssets34Stage5Navigation");
    for (UIView *child in controller.view.subviews)
        if (navClass && [child isKindOfClass:navClass]) { navigation = child; break; }
    KWFInstall(); KDGInstallActions();
    KWInstall(controller.view, navigation, controller);
    KDInstall(controller.view, navigation);
    KCInstallActionHook(navClass);
    KCInstall(controller);
    KAInstall(controller,navigation);
    KNIInstall(controller,navigation);
    KPSInstall(controller);
    UIButton *more = (UIButton *)[controller.view viewWithTag:0x46535050];
    if (!navigation || ![more isKindOfClass:UIButton.class] || more.menu ||
        ![[more actionsForTarget:navigation forControlEvent:UIControlEventTouchUpInside]
          containsObject:@"ffStage5Action:"]) return;
    __weak UIView *weakNav = navigation;
    __weak UIViewController *weakController = controller;
    UIAction *(^legacy)(NSString *, NSString *, NSInteger) = ^UIAction *(NSString *title, NSString *icon, NSInteger tag) {
        return [UIAction actionWithTitle:title image:[UIImage systemImageNamed:icon]
            identifier:[NSString stringWithFormat:@"kernal.legacy.%lx", (long)tag]
            handler:^(__kindof UIAction *action) { KMForward(weakNav, tag); }];
    };
    UIAction *shortcuts = [UIAction actionWithTitle:@"Agregar accesos rápidos"
        image:[UIImage systemImageNamed:@"square.grid.2x2"] identifier:@"kernal.shortcuts"
        handler:^(__kindof UIAction *action) { KMOpenShortcuts(weakController); }];
    UIAction *logout = legacy(@"Cerrar sesión", @"rectangle.portrait.and.arrow.right", 0x4653A130);
    logout.attributes = UIMenuElementAttributesDestructive;
    UIAction *telegram = [UIAction actionWithTitle:@"Canal de Telegram"
        image:[UIImage systemImageNamed:@"paperplane.fill"] identifier:@"kernal.telegram"
        handler:^(__kindof UIAction *action) {
            [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://t.me/JvztxnXchannel"]
                options:@{} completionHandler:nil];
        }];
    more.menu = [UIMenu menuWithTitle:@"" image:nil identifier:KMMenuID options:0 children:@[
        legacy(@"Actualizar datos", @"arrow.clockwise", 0x46535051),
        KUUpdateAction(weakController),
        legacy(@"Cambiar Player ID", @"person.crop.circle", 0x46535052), shortcuts, telegram, logout]];
    [more removeTarget:navigation action:NSSelectorFromString(@"ffStage5Action:")
        forControlEvents:UIControlEventTouchUpInside];
    more.showsMenuAsPrimaryAction = YES;
    [more setTitle:nil forState:UIControlStateNormal];
    [more setImage:[UIImage systemImageNamed:@"ellipsis"] forState:UIControlStateNormal];
    // Preserve the original screen's tint, position and touch area.
    more.accessibilityLabel = @"Opciones de KERNAL";
}

static void KMLayout(id self, SEL cmd) {
    if (KMOriginalLayout) ((void (*)(id, SEL))KMOriginalLayout)(self, cmd);
    KMInstall(self);
}

__attribute__((constructor)) static void KMStart(void) {
    KGRInstall();KRAInstall();

    dispatch_async(dispatch_get_main_queue(), ^{
        KIDInstall();
        KCLogoutExtra=KALogout;
        KCInstallLoginHook();
        KLInstall();
        KRInstall();
        Class cls = NSClassFromString(@"MainViewController");
        SEL selector = @selector(viewDidLayoutSubviews);
        Method method = cls ? class_getInstanceMethod(cls, selector) : NULL;
        if (!method) return;
        KMOriginalLayout = method_getImplementation(method);
        // Add a class-owned override if inherited; never mutate UIViewController.
        if (!class_addMethod(cls, selector, (IMP)KMLayout, method_getTypeEncoding(method)))
            KMOriginalLayout = method_setImplementation(class_getInstanceMethod(cls, selector), (IMP)KMLayout);
    });
}

