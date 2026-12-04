// Extend the existing selection/apply path; the AssetManager owns backups,
// container validation, destination lookup, file replacement and restoration.
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <dlfcn.h>
// Stable engine IDs: option 2 (green stars) is retired. Never renumber resources.
static const NSInteger KWCount=6;
static const NSInteger KWMaxOption=7;
static NSInteger KWOption(NSInteger logical){return logical>=0&&logical<KWCount?((NSInteger[]){1,3,4,5,6,7})[logical]:0;}
static NSInteger KWLogical(NSInteger option){for(NSInteger i=0;i<KWCount;i++)if(KWOption(i)==option)return i;return KWCount;}
static BOOL KWAllowed(NSInteger option){return option==1||(option>=3&&option<=KWMaxOption);}
static const void *KWLoadedKey=&KWLoadedKey;
static NSInteger (*KWOriginalIndex)(id,SEL);
static void (*KWOriginalApply)(id,SEL,void(^)(BOOL,NSString *));
static Ivar KWIndexIvar;
static BOOL KWNewHooksReady;
static BOOL KWUpdateBlocked(void){BOOL(*blocked)(void)=dlsym(RTLD_DEFAULT,"KernalAppUpdateAccessBlocked");return blocked&&blocked();}
static NSString *KWName(NSInteger option){return KWAllowed(option)?@[@"Arma 1",@"Arma 2",@"Holo Fuego",@"Holo Halloween",@"Holo Calavera",@"Holo Verde",@"Holo Sangre"][option-1]:@"Sin arma";}
static NSString *KWLogo(NSInteger option){return option>=3&&option<=KWMaxOption?@[@"holo-fuego.png",@"holo-halloween.png",@"holo-calavera.png",@"holo-verde.png",@"holo-sangre.png"][option-3]:nil;}
static NSString *KWResource(NSInteger option){return [NSString stringWithFormat:@"Shaders/shader%ld/shaders.P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D",(long)option];}
static UIImage *KWNewImage(NSInteger option){NSString *name=KWLogo(option);return name?[UIImage imageWithContentsOfFile:[NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:[@"WeaponLogos"stringByAppendingPathComponent:name]]]:nil;}
static NSInteger KWIndex(id object,SEL command){
 @synchronized(object){
  if(!objc_getAssociatedObject(object,KWLoadedKey)){
   // Let the unchanged getter hydrate its original state once.
   if(KWOriginalIndex)KWOriginalIndex(object,command);
   id saved=[NSUserDefaults.standardUserDefaults objectForKey:@"FFAssets510.SelectedShader"];
   if([saved isKindOfClass:NSNumber.class]&&CFGetTypeID((__bridge CFTypeRef)saved)!=CFBooleanGetTypeID()&&[saved doubleValue]==[saved integerValue]&&[saved integerValue]>=1&&[saved integerValue]<=KWMaxOption){NSInteger value=[saved integerValue];memcpy((char *)(__bridge void *)object+ivar_getOffset(KWIndexIvar),&value,sizeof(value));}
   objc_setAssociatedObject(object,KWLoadedKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  }
  NSInteger value=0;memcpy(&value,(char *)(__bridge void *)object+ivar_getOffset(KWIndexIvar),sizeof(value));// Discard only the selection flag. Keep the old applied-choice receipt and
  // engine backup intact so Apagar can restore normally; never write game files.
  if(value==2){SEL clear=NSSelectorFromString(@"setArmaSelected:");if([object respondsToSelector:clear])((void(*)(id,SEL,BOOL))objc_msgSend)(object,clear,NO);}
  return value>=1&&value<=KWMaxOption?value:1;
 }
}
static void KWApply(id object,SEL command,void(^completion)(BOOL,NSString *)){
 if(!KWFAllowed()){KWFError(nil);if(completion)completion(NO,@"Las armas están deshabilitadas por el administrador.");return;}
 KDGEvent(@"weapon.apply",@"info",@{@"area":@"weapon"});
 if(KWUpdateBlocked()){if(completion)completion(NO,@"Actualización obligatoria pendiente.");return;}
 id selection=((id(*)(id,SEL))objc_msgSend)(NSClassFromString(@"SelectionManager"),@selector(shared));
 NSInteger index=selection?((NSInteger(*)(id,SEL))objc_msgSend)(selection,NSSelectorFromString(@"selectedWeaponIndex")):0;
 if(!KWAllowed(index)){if(completion)completion(NO,@"Esta arma ya no está disponible. Elige otra arma.");return;}
 if(index==1){if(KWOriginalApply)KWOriginalApply(object,command,completion);else if(completion)completion(NO,@"Operación de arma no disponible.");return;}
 if(index<3||index>KWMaxOption){if(completion)completion(NO,@"Arma no válida.");return;}
 Class cls=NSClassFromString(@"AssetManager");id assets=[cls respondsToSelector:@selector(shared)]?((id(*)(id,SEL))objc_msgSend)(cls,@selector(shared)):nil;
 SEL replace=NSSelectorFromString(@"replaceShaderForOption:error:");NSError *error=nil;
 BOOL success=assets&&[assets respondsToSelector:replace]&&((BOOL(*)(id,SEL,NSInteger,NSError **))objc_msgSend)(assets,replace,index,&error);
 if(success)[NSUserDefaults.standardUserDefaults setInteger:index forKey:@"FFAssets510.SelectedShader"];
 if(completion)completion(success,error.localizedDescription?: (success?nil:@"No se pudo aplicar el arma seleccionada."));
}
static BOOL KWHookWeapons(void){
 if(KWNewHooksReady)return YES;
 Class selection=NSClassFromString(@"SelectionManager"),action=NSClassFromString(@"ActionManager");
 SEL index=NSSelectorFromString(@"selectedWeaponIndex"),apply=NSSelectorFromString(@"performShaderOperationWithCompletion:");Method getter=class_getInstanceMethod(selection,index),method=class_getInstanceMethod(action,apply);
 Ivar field=class_getInstanceVariable(selection,"_selectedWeaponIndex");
 if(!getter||!method||!field||strcmp(ivar_getTypeEncoding(field),@encode(NSInteger))||ivar_getOffset(field)<0||(NSUInteger)ivar_getOffset(field)+sizeof(NSInteger)>class_getInstanceSize(selection)||method_getNumberOfArguments(getter)!=2||method_getNumberOfArguments(method)!=3)return NO;
 char *type=method_copyReturnType(getter);BOOL valid=type&&!strcmp(type,@encode(NSInteger));free(type);if(!valid)return NO;
 char *result=method_copyReturnType(method),*arg=method_copyArgumentType(method,2);valid=result&&!strcmp(result,"v")&&arg&&!strcmp(arg,"@?");free(result);free(arg);if(!valid)return NO;
 KWIndexIvar=field;KWOriginalIndex=(void *)method_setImplementation(getter,(IMP)KWIndex);KWOriginalApply=(void *)method_setImplementation(method,(IMP)KWApply);KWNewHooksReady=YES;return YES;
}
