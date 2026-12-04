// Observable application operations only. Never reads field values into a report.
#import <sys/sysctl.h>
#import <dlfcn.h>
#import <WebKit/WebKit.h>

static BOOL KDGIdentifier(id value){return [value isKindOfClass:NSString.class]&&[value length]>0&&[value length]<=128&&[value rangeOfString:@"^[A-Za-z_][A-Za-z0-9_.:<>-]*$" options:NSRegularExpressionSearch].location!=NSNotFound;}
static NSDictionary *KDGDeviceContext(void){
 NSOperatingSystemVersion v=NSProcessInfo.processInfo.operatingSystemVersion;char hardware[128]={0},build[128]={0};size_t size=sizeof(hardware);sysctlbyname("hw.machine",hardware,&size,NULL,0);size=sizeof(build);sysctlbyname("kern.osversion",build,&size,NULL,0);
 NSString *machine=[NSString stringWithUTF8String:hardware]?:@"unknown",*osBuild=[NSString stringWithUTF8String:build]?:@"unknown";
 if([machine rangeOfString:@"^(?:iPhone[0-9]+,[0-9]+|iPad[0-9]+,[0-9]+|iPod[0-9]+,[0-9]+|arm64|x86_64|unknown)$"options:NSRegularExpressionSearch].location==NSNotFound)machine=@"unknown";
 if([osBuild rangeOfString:@"^[A-Za-z0-9.]{1,32}$"options:NSRegularExpressionSearch].location==NSNotFound)osBuild=@"unknown";
 NSString *app=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleVersion"]?:@"0";if([app rangeOfString:@"^[0-9.]{1,32}$"options:NSRegularExpressionSearch].location==NSNotFound)app=@"0";
 return @{@"os_version":[NSString stringWithFormat:@"%ld.%ld.%ld",(long)v.majorVersion,(long)v.minorVersion,(long)v.patchVersion],@"os_build":osBuild,@"hardware":machine,@"app_build":app};
}
static NSString *KDGActivationState(void){
 NSString *support=NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,NSUserDomainMask,YES).firstObject,*path=[support stringByAppendingPathComponent:@"KERNAL/ActivationOrder-v1.plist"];struct stat st;
 if(lstat(path.fileSystemRepresentation,&st))return errno==ENOENT?@"inactive":@"unavailable";
 if(!S_ISREG(st.st_mode)||st.st_size<=0||st.st_size>4096)return @"uncertain";
 NSData *data=[NSData dataWithContentsOfFile:path];id value=data?[NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:nil error:nil]:nil;NSString *state=[value isKindOfClass:NSDictionary.class]?value[@"state"]:nil;
 return state&&[@[@"active",@"inactive",@"activating",@"deactivating",@"uncertain"]containsObject:state]?state:@"uncertain";
}
static NSString *KDGMessageCause(id message){
 if(![message isKindOfClass:NSString.class]||![message length])return @"NO_ERROR_OBJECT";
 // Stable local templates only: raw provider/user/URL text never leaves the app.
 if([message isEqual:@"No se ejecutó otra operación. Alterna Activar y Apagar."])return @"ORDER_REJECTED";
 if([message isEqual:@"Actualización obligatoria pendiente."])return @"UPDATE_REQUIRED";
 if([message isEqual:@"Las armas están deshabilitadas por el administrador."])return @"WEAPONS_DISABLED";
 NSDictionary *templates=@{@"No se pudo crear el directorio de destino":@"DIRECTORY_CREATE_FAILED",@"No se pudo abrir Free Fire en este dispositivo.":@"GAME_OPEN_FAILED",@"No se pudo comprobar la ruta o su respaldo. No se cambiaron archivos.":@"ROUTE_VALIDATION_FAILED"};if(templates[message])return templates[message];
 return @"UNCLASSIFIED_NATIVE_FAILURE";
}
static NSString *KDGDomain(id domain){return [@[@"NSCocoaErrorDomain",@"NSPOSIXErrorDomain",@"NSOSStatusErrorDomain",@"NSURLErrorDomain",@"KERNAL.Routes",@"KERNAL.WeaponControl",@"NEVPNErrorDomain",@"NSNetServicesErrorDomain"]containsObject:domain]?domain:@"other";}
static NSDictionary *KDGErrorAttrs(NSError *error){
 if(![error isKindOfClass:NSError.class])return @{@"cause_code":@"NO_ERROR_OBJECT",@"error_domain":@"none"};
 NSString *domain=KDGDomain(error.domain),*cause=KDGMessageCause(error.localizedDescription);
 if([domain isEqual:NSURLErrorDomain]){cause=error.code==NSURLErrorTimedOut?@"NETWORK_TIMEOUT":error.code==NSURLErrorCancelled?@"NETWORK_CANCELLED":error.code==NSURLErrorNotConnectedToInternet?@"NETWORK_OFFLINE":(error.code<=NSURLErrorSecureConnectionFailed&&error.code>=NSURLErrorClientCertificateRequired)?@"NETWORK_TLS":@"URL_ERROR";}
 else if([domain isEqual:NSCocoaErrorDomain])cause=@"COCOA_ERROR";else if([domain isEqual:NSPOSIXErrorDomain])cause=@"POSIX_ERROR";else if([domain isEqual:NSOSStatusErrorDomain])cause=@"OSSTATUS_ERROR";else if([domain isEqual:@"NEVPNErrorDomain"])cause=@"NEVPN_ERROR";else if([domain isEqual:@"NSNetServicesErrorDomain"])cause=@"BONJOUR_ERROR";else if([domain isEqual:@"KERNAL.Routes"])cause=@"ROUTE_VALIDATION_FAILED";else if([domain isEqual:@"KERNAL.WeaponControl"])cause=@"WEAPONS_DISABLED";
 NSMutableDictionary *out=[@{@"cause_code":cause,@"error_domain":domain,@"code":@(error.code)}mutableCopy];id underlying=error.userInfo[NSUnderlyingErrorKey];if([underlying isKindOfClass:NSError.class]){out[@"underlying_domain"]=KDGDomain([underlying domain]);out[@"underlying_code"]=@([underlying code]);}return out;
}
static id KDGShared(NSString *name){Class cls=NSClassFromString(name);SEL s=NSSelectorFromString(@"shared");return [cls respondsToSelector:s]?((id(*)(id,SEL))objc_msgSend)(cls,s):nil;}
static BOOL KDGBool(id obj,NSString *name){SEL s=NSSelectorFromString(name);return [obj respondsToSelector:s]?((BOOL(*)(id,SEL))objc_msgSend)(obj,s):NO;}
static NSDictionary *KDGSnapshot(id manager){
 id selection=KDGShared(@"SelectionManager");NSMutableDictionary *d=[@{@"before_state":KDGActivationState(),@"busy":@(KDGBool(manager,@"isOperating")?1:0),@"has_selection":@(KDGBool(selection,@"hasAnySelection")?1:0),@"cache_selected":@(KDGBool(selection,@"needsCacheOperation")?1:0),@"weapon_selected":@(KDGBool(selection,@"armaSelected")?1:0)}mutableCopy];
 NSInteger(*assetGeneration)(void)=dlsym(RTLD_DEFAULT,"KernalRemoteAssetGeneration");if(assetGeneration)d[@"asset_generation"]=@(assetGeneration());BOOL(*weapons)(void)=dlsym(RTLD_DEFAULT,"KernalWeaponsEnabled");d[@"weapons_enabled"]=@(weapons&&weapons()?1:0);return d;
}
@interface KDGTrace:NSObject
@property(nonatomic,strong)NSMutableDictionary *active;
+(instancetype)shared;
@end
@implementation KDGTrace
+(instancetype)shared{static KDGTrace *value;static dispatch_once_t once;dispatch_once(&once,^{value=self.new;value.active=NSMutableDictionary.new;});return value;}
@end
static NSString *KDGCurrentOperation(void){KDGTrace *t=KDGTrace.shared;@synchronized(t){return t.active.count==1?t.active.allKeys.firstObject:nil;}}
static NSMutableDictionary *KDGOperationAttrs(NSString *operation,NSString *step){NSMutableDictionary *v=[@{@"operation":operation,@"step":step}mutableCopy];NSString *parent=KDGCurrentOperation();if(parent)v[@"parent_id"]=parent;return v;}
static void KDGRememberError(NSDictionary *attrs){KDGTrace *t=KDGTrace.shared;@synchronized(t){if(t.active.count==1){NSMutableDictionary *d=t.active.allValues.firstObject,*merged=[d[@"last_error"]mutableCopy]?:NSMutableDictionary.new;BOOL unknown=[@[@"NO_ERROR_OBJECT",@"UNCLASSIFIED_NATIVE_FAILURE"]containsObject:attrs[@"cause_code"]];if(merged.count&&unknown&&!attrs[@"error_domain"])return;[merged addEntriesFromDictionary:attrs];d[@"last_error"]=merged;}}}
static void KDGRunOperation(id manager,SEL selector,void(^completion)(BOOL,NSString *),BOOL activate){
 void(*assetBoundary)(BOOL,BOOL)=dlsym(RTLD_DEFAULT,"KernalRemoteAssetBoundary");if(assetBoundary)assetBoundary(YES,activate);
 NSString *op=NSUUID.UUID.UUIDString.lowercaseString,*name=activate?@"activation":@"deactivation";NSTimeInterval started=NSProcessInfo.processInfo.systemUptime;NSDictionary *snapshot=KDGSnapshot(manager);NSMutableDictionary *begin=[snapshot mutableCopy];begin[@"operation_id"]=op;begin[@"operation"]=name;begin[@"step"]=@"begin";
 KDGTrace *trace=KDGTrace.shared;@synchronized(trace){trace.active[op]=[@{@"operation":name}mutableCopy];}KDGEvent(@"operation.begin",@"info",begin);KDGEvent(activate?@"activation.start":@"deactivation.start",@"info",begin);
 NSObject *lock=NSObject.new;__block NSUInteger count=0;__block BOOL timedOut=NO;
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,90*NSEC_PER_SEC),dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{@synchronized(lock){if(count)return;timedOut=YES;}KDGEvent(@"diagnostics.callback_timeout",@"error",@{@"operation_id":op,@"operation":name,@"step":@"timeout",@"cause_code":@"CALLBACK_TIMEOUT",@"duration_ms":@90000});@synchronized(trace){[trace.active removeObjectForKey:op];}});
 void(^callback)(BOOL,NSString *)=^(BOOL okay,NSString *message){NSUInteger current;BOOL late;@synchronized(lock){current=++count;late=timedOut;}
  NSMutableDictionary *attrs=[@{@"operation_id":op,@"operation":name,@"step":@"callback",@"outcome":okay?@"ok":@"failed",@"duration_ms":@((long long)((NSProcessInfo.processInfo.systemUptime-started)*1000)),@"after_state":KDGActivationState(),@"late":@(late?1:0),@"callback_count":@(current)}mutableCopy];
  if(!okay){NSString *cause=KDGMessageCause(message);attrs[@"cause_code"]=cause;@synchronized(trace){NSDictionary *error=trace.active[op][@"last_error"];if(error)[attrs addEntriesFromDictionary:error];}if([cause isEqual:@"ORDER_REJECTED"])attrs[@"cause_code"]=cause;}
  BOOL ignored=[attrs[@"cause_code"]isEqual:@"ORDER_REJECTED"];if(ignored)attrs[@"outcome"]=@"ignored";
  KDGEvent(@"operation.result",ignored?@"warning":okay?@"info":@"error",attrs);KDGEvent(activate?@"activation.result":@"deactivation.result",ignored?@"warning":okay?@"info":@"error",attrs);
  @synchronized(trace){[trace.active removeObjectForKey:op];}if(okay&&assetBoundary)assetBoundary(NO,activate);if(completion)completion(okay,message);
 };
 if(activate)KDGActivateOriginal(manager,selector,callback);else KDGDeactivateOriginal(manager,selector,callback);
}

// Method replacements are per-class, ABI-checked, and forward arguments/result.
static NSMutableDictionary *KDGOriginals;
static IMP KDGOriginal(id object,SEL selector){@synchronized(KDGTrace.class){Class cls=[object class];while(cls){IMP p=[KDGOriginals[[NSStringFromClass(cls)stringByAppendingFormat:@"/%@",NSStringFromSelector(selector)]]pointerValue];if(p)return p;cls=class_getSuperclass(cls);}return NULL;}}
static BOOL KDGHook(Class cls,NSString *name,IMP replacement,const char *returnType,NSArray<NSString *> *arguments){
 if(!cls)return NO;SEL sel=NSSelectorFromString(name);NSString *key=[NSStringFromClass(cls)stringByAppendingFormat:@"/%@",name];if(KDGOriginals[key])return YES;Method m=class_getInstanceMethod(cls,sel);if(!m||method_getNumberOfArguments(m)!=arguments.count+2)return NO;
 char type[128]={0};method_getReturnType(m,type,sizeof(type));if(strcmp(type,returnType)&&!(returnType[0]=='B'&&type[0]=='c'&&!type[1]))return NO;
 for(NSUInteger i=0;i<arguments.count;i++){method_getArgumentType(m,(unsigned)i+2,type,sizeof(type));if(strcmp(type,arguments[i].UTF8String))return NO;}
 IMP prior=method_getImplementation(m);if(prior==replacement)return YES;@synchronized(KDGTrace.class){KDGOriginals[key]=[NSValue valueWithPointer:prior];}if(!class_addMethod(cls,sel,replacement,method_getTypeEncoding(m)))method_setImplementation(class_getInstanceMethod(cls,sel),replacement);return YES;
}
static NSString *KDGFileRole(id key){return key&&[@[@"shaders",@"cache_res"]containsObject:key]?key:@"unknown";}
static NSString *KDGAssetOperation(SEL sel){NSString *name=NSStringFromSelector(sel);if([name hasPrefix:@"restore"])return @"asset.restore";if([name hasPrefix:@"createBackup"])return @"asset.backup";if([name hasPrefix:@"verify"])return @"asset.verify";if([name hasPrefix:@"replaceShader"])return @"shader.apply";if([name hasPrefix:@"replaceCache"])return @"cache.apply";return @"asset.replace";}
static BOOL KDGAssetKey(id self,SEL sel,id key,NSError **error){
 NSString *op=KDGAssetOperation(sel);NSMutableDictionary *a=KDGOperationAttrs(op,@"invoke");a[@"file_role"]=KDGFileRole(key);a[@"method"]=NSStringFromSelector(sel);KDGEvent(@"operation.step",@"info",a);NSTimeInterval t=NSProcessInfo.processInfo.systemUptime;
 BOOL okay=((BOOL(*)(id,SEL,id,NSError **))KDGOriginal(self,sel))(self,sel,key,error);a[@"outcome"]=okay?@"ok":@"failed";a[@"duration_ms"]=@((long long)((NSProcessInfo.processInfo.systemUptime-t)*1000));a[@"step"]=@"end";
 if(!okay){NSDictionary *d=KDGErrorAttrs(error?*error:nil);[a addEntriesFromDictionary:d];KDGRememberError(d);}KDGEvent(@"asset.result",okay?@"info":@"error",a);return okay;
}
static BOOL KDGAssetReplace(id self,SEL sel,id key,id file,NSError **error){
 NSMutableDictionary *a=KDGOperationAttrs(@"asset.replace",@"invoke");a[@"file_role"]=KDGFileRole(key);a[@"method"]=NSStringFromSelector(sel);KDGEvent(@"operation.step",@"info",a);NSTimeInterval t=NSProcessInfo.processInfo.systemUptime;BOOL okay=((BOOL(*)(id,SEL,id,id,NSError **))KDGOriginal(self,sel))(self,sel,key,file,error);a[@"outcome"]=okay?@"ok":@"failed";a[@"duration_ms"]=@((long long)((NSProcessInfo.processInfo.systemUptime-t)*1000));a[@"step"]=@"end";if(!okay){NSDictionary *d=KDGErrorAttrs(error?*error:nil);[a addEntriesFromDictionary:d];KDGRememberError(d);}KDGEvent(@"asset.result",okay?@"info":@"error",a);return okay;
}
static BOOL KDGAssetOption(id self,SEL sel,NSInteger option,NSError **error){
 NSMutableDictionary *a=KDGOperationAttrs(@"shader.apply",@"invoke");a[@"option"]=@(option);a[@"file_role"]=@"shaders";a[@"method"]=NSStringFromSelector(sel);KDGEvent(@"operation.step",@"info",a);NSTimeInterval t=NSProcessInfo.processInfo.systemUptime;BOOL okay=((BOOL(*)(id,SEL,NSInteger,NSError **))KDGOriginal(self,sel))(self,sel,option,error);a[@"outcome"]=okay?@"ok":@"failed";a[@"duration_ms"]=@((long long)((NSProcessInfo.processInfo.systemUptime-t)*1000));a[@"step"]=@"end";if(!okay){NSDictionary *d=KDGErrorAttrs(error?*error:nil);[a addEntriesFromDictionary:d];KDGRememberError(d);}KDGEvent(@"asset.result",okay?@"info":@"error",a);return okay;
}
static id KDGContainer(id self,SEL sel){NSTimeInterval t=NSProcessInfo.processInfo.systemUptime;id result=((id(*)(id,SEL))KDGOriginal(self,sel))(self,sel);NSMutableDictionary *a=KDGOperationAttrs(@"container.resolve",@"end");a[@"method"]=NSStringFromSelector(sel);a[@"available"]=@(result?1:0);a[@"duration_ms"]=@((long long)((NSProcessInfo.processInfo.systemUptime-t)*1000));if(!result)a[@"cause_code"]=@"CONTAINER_UNAVAILABLE";KDGEvent(@"container.result",result?@"info":@"warning",a);return result;}
static void KDGContainerError(id self,SEL sel,id error){((void(*)(id,SEL,id))KDGOriginal(self,sel))(self,sel,error);if(!error)return;NSMutableDictionary *a=KDGOperationAttrs(@"container.error",@"end");NSDictionary *d=[error isKindOfClass:NSError.class]?KDGErrorAttrs(error):@{@"cause_code":KDGMessageCause(error)};[a addEntriesFromDictionary:d];KDGRememberError(d);KDGEvent(@"operation.error",@"error",a);}
static void KDGStage(id self,SEL sel,void(^completion)(BOOL,NSString *)){
 NSString *operation=[NSStringFromSelector(sel)hasPrefix:@"performCache"]?@"cache.apply":[NSStringFromSelector(sel)hasPrefix:@"performShader"]?@"shader.apply":@"game.open";NSMutableDictionary *a=KDGOperationAttrs(operation,@"invoke");a[@"method"]=NSStringFromSelector(sel);KDGEvent(@"operation.step",@"info",a);NSTimeInterval t=NSProcessInfo.processInfo.systemUptime;
 ((void(*)(id,SEL,void(^)(BOOL,NSString *)))KDGOriginal(self,sel))(self,sel,^(BOOL okay,NSString *message){NSMutableDictionary *v=[a mutableCopy];v[@"step"]=@"callback";v[@"duration_ms"]=@((long long)((NSProcessInfo.processInfo.systemUptime-t)*1000));v[@"outcome"]=okay?@"ok":@"failed";if(!okay){v[@"cause_code"]=KDGMessageCause(message);KDGRememberError(@{@"cause_code":v[@"cause_code"]});}KDGEvent(@"operation.step",okay?@"info":@"error",v);if(completion)completion(okay,message);});
}
static BOOL KDGGuardSave(id self,SEL sel,id state){NSTimeInterval t=NSProcessInfo.processInfo.systemUptime;BOOL result=((BOOL(*)(id,SEL,id))KDGOriginal(self,sel))(self,sel,state);int observed=errno;NSMutableDictionary *v=KDGOperationAttrs(@"guard.save",@"persist");v[@"state_saved"]=@(result?1:0);v[@"duration_ms"]=@((long long)((NSProcessInfo.processInfo.systemUptime-t)*1000));if([@[@"active",@"inactive",@"activating",@"deactivating",@"uncertain"]containsObject:state])v[@"after_state"]=state;if(!result)v[@"errno_observed"]=@(observed);KDGEvent(@"guard.transition",result?@"info":@"error",v);errno=observed;return result;}
static BOOL KDGGuardAllows(id self,SEL sel,NSInteger op){BOOL result=((BOOL(*)(id,SEL,NSInteger))KDGOriginal(self,sel))(self,sel,op);NSMutableDictionary *a=KDGOperationAttrs(op==1?@"activation":@"deactivation",@"preflight");a[@"available"]=@(result?1:0);a[@"method"]=@"allows:";a[@"option"]=@(op);KDGEvent(@"guard.transition",@"info",a);return result;}
static id KDGGuardBegin(id self,SEL sel,NSInteger op){id result=((id(*)(id,SEL,NSInteger))KDGOriginal(self,sel))(self,sel,op);NSMutableDictionary *v=KDGOperationAttrs(@"guard.begin",@"end");v[@"outcome"]=result?@"ok":@"ignored";v[@"option"]=@(op);if(!result)v[@"cause_code"]=@"ORDER_REJECTED";KDGEvent(@"guard.transition",result?@"info":@"warning",v);return result;}
static BOOL KDGGuardFinish(id self,SEL sel,id receipt,NSInteger op,BOOL success){BOOL result=((BOOL(*)(id,SEL,id,NSInteger,BOOL))KDGOriginal(self,sel))(self,sel,receipt,op,success);NSMutableDictionary *v=KDGOperationAttrs(@"guard.finish",@"end");v[@"outcome"]=result?@"ok":@"ignored";v[@"option"]=@(op);v[@"available"]=@(success?1:0);v[@"after_state"]=KDGActivationState();KDGEvent(@"guard.transition",result?@"info":@"warning",v);return result;}
static void KDGSelectionInteger(id self,SEL sel,NSInteger value){((void(*)(id,SEL,NSInteger))KDGOriginal(self,sel))(self,sel,value);NSMutableDictionary *a=KDGOperationAttrs([NSStringFromSelector(sel)containsString:@"Weapon"]?@"selection.weapon":@"selection.body",@"end");a[@"method"]=NSStringFromSelector(sel);a[@"option"]=@(value);KDGEvent(@"selection.change",@"info",a);}

static BOOL KDGOwnName(NSString *name){return KDGIdentifier(name)&&([name hasPrefix:@"Kernal"]||[name hasPrefix:@"FFAssets"]||[name hasPrefix:@"MainViewController"]||[name hasPrefix:@"LoginViewController"]||[name hasPrefix:@"KIDEditor"]);}
static NSString *KDGScreen(UIView *view){UIResponder *p=view;for(NSUInteger i=0;p&&i<32;i++,p=p.nextResponder)if([p isKindOfClass:UIViewController.class]&&KDGOwnName(NSStringFromClass(p.class)))return NSStringFromClass(p.class);UIViewController *root=view.window.rootViewController;if(!KDGOwnName(NSStringFromClass(root.class)))return nil;UIViewController *top=root;for(NSUInteger i=0;top.presentedViewController&&i<12;i++)top=top.presentedViewController;return KDGIdentifier(NSStringFromClass(top.class))?NSStringFromClass(top.class):nil;}
static BOOL KDGSendAction(id self,SEL sel,SEL action,id target,id sender,UIEvent *event){
 NSString *screen=[sender isKindOfClass:UIView.class]?KDGScreen(sender):nil;BOOL owned=screen||KDGOwnName(NSStringFromClass([target class]));NSMutableDictionary *a=NSMutableDictionary.new;
 if(owned){if(screen)a[@"screen"]=screen;if(KDGIdentifier(NSStringFromSelector(action)))a[@"method"]=NSStringFromSelector(action);if(KDGIdentifier(NSStringFromClass([target class])))a[@"component"]=NSStringFromClass([target class]);if([sender isKindOfClass:UIControl.class]){a[@"enabled"]=@([(UIControl*)sender isEnabled]?1:0);a[@"tag"]=@([(UIControl*)sender tag]);}a[@"phase"]=@"start";KDGEvent(@"ui.control",@"info",a);}
 BOOL result=((BOOL(*)(id,SEL,SEL,id,id,UIEvent *))KDGOriginal(self,sel))(self,sel,action,target,sender,event);if(owned){a[@"phase"]=@"finish";a[@"outcome"]=result?@"ok":@"ignored";KDGEvent(@"ui.control",@"info",a);}return result;
}
static const void *KDGTouchState=&KDGTouchState;
static void KDGSendEvent(id self,SEL sel,UIEvent *event){
 if(event.type==UIEventTypeTouches)for(UITouch *touch in event.allTouches){UIView *view=touch.view;NSString *screen=KDGScreen(view);if(!screen)continue;NSMutableDictionary *s=objc_getAssociatedObject(touch,KDGTouchState);NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
  if(touch.phase==UITouchPhaseBegan){s=[@{@"start":@(now),@"last":@(now),@"moves":@0,@"coalesced":@0}mutableCopy];objc_setAssociatedObject(touch,KDGTouchState,s,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}if(!s)continue;
  if(touch.phase==UITouchPhaseMoved){s[@"moves"]=@([s[@"moves"]integerValue]+1);if(now-[s[@"last"]doubleValue]<.1){s[@"coalesced"]=@([s[@"coalesced"]integerValue]+1);continue;}}
  if(touch.phase!=UITouchPhaseBegan&&touch.phase!=UITouchPhaseMoved&&touch.phase!=UITouchPhaseEnded&&touch.phase!=UITouchPhaseCancelled)continue;
  CGPoint point=[touch locationInView:view.window];CGSize size=view.window.bounds.size;NSMutableDictionary *a=[@{@"screen":screen,@"gesture":touch.phase==UITouchPhaseBegan?@"began":touch.phase==UITouchPhaseMoved?@"moved":touch.phase==UITouchPhaseEnded?@"ended":@"cancelled",@"x":@(MAX(0,MIN(1000,(NSInteger)(point.x/MAX(size.width,1)*1000)))),@"y":@(MAX(0,MIN(1000,(NSInteger)(point.y/MAX(size.height,1)*1000)))),@"duration_ms":@((NSInteger)((now-[s[@"start"]doubleValue])*1000)),@"moves":s[@"moves"],@"coalesced_count":s[@"coalesced"]}mutableCopy];if(KDGIdentifier(NSStringFromClass(view.class)))a[@"control"]=NSStringFromClass(view.class);s[@"last"]=@(now);KDGEvent(@"ui.touch",@"info",a);
 }((void(*)(id,SEL,UIEvent *))KDGOriginal(self,sel))(self,sel,event);
}
static void KDGControllerAppear(id self,SEL sel,BOOL animated){((void(*)(id,SEL,BOOL))KDGOriginal(self,sel))(self,sel,animated);KDGEvent(@"ui.screen",@"info",@{@"screen":NSStringFromClass([self class]),@"phase":@"finish"});}
static void KDGControllerDisappear(id self,SEL sel,BOOL animated){KDGEvent(@"ui.screen",@"info",@{@"screen":NSStringFromClass([self class]),@"phase":@"start"});((void(*)(id,SEL,BOOL))KDGOriginal(self,sel))(self,sel,animated);}
static void KDGInstallDetailHooks(void){
 static BOOL ui=NO,complete=NO;static NSTimeInterval lastAttempt=0;NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;if(complete||now-lastAttempt<2)return;lastAttempt=now;static NSMutableSet *reported;static dispatch_once_t once;dispatch_once(&once,^{KDGOriginals=NSMutableDictionary.new;reported=NSMutableSet.new;});
 Class assets=NSClassFromString(@"AssetManager"),actions=NSClassFromString(@"ActionManager"),guard=NSClassFromString(@"KAGOrder"),selection=NSClassFromString(@"SelectionManager");NSUInteger hooked=0,expected=0;
#define DH(cls,name,imp,ret,args) do{expected++;if(KDGHook(cls,name,(IMP)imp,ret,args))hooked++;}while(0)
 for(NSString *name in @[@"createBackupForFileKey:error:",@"restoreOriginalForFileKey:error:",@"replaceCacheResForZone:error:",@"verifyCacheResReplacementForZone:error:"])DH(assets,name,KDGAssetKey,"B",(@[@"@",@"^@"]));
 DH(assets,@"replaceFileKey:withDownloadedFile:error:",KDGAssetReplace,"B",(@[@"@",@"@",@"^@"]));DH(assets,@"replaceShaderForOption:error:",KDGAssetOption,"B",(@[@"q",@"^@"]));
 for(NSString *name in @[@"freeFireDataContainer",@"resolvedCacheTargetPath"])DH(assets,name,KDGContainer,"@",(@[]));DH(assets,@"setLastContainerError:",KDGContainerError,"v",(@[@"@"]));
 for(NSString *name in @[@"performCacheOperationWithCompletion:",@"performShaderOperationWithCompletion:",@"openFreeFireWithCompletion:"])DH(actions,name,KDGStage,"v",(@[@"@?"]));
 DH(guard,@"save:",KDGGuardSave,"B",(@[@"@"]));DH(guard,@"begin:",KDGGuardBegin,"@",(@[@"q"]));DH(guard,@"finish:operation:success:",KDGGuardFinish,"B",(@[@"@",@"q",@"B"]));
 DH(guard,@"allows:",KDGGuardAllows,"B",(@[@"q"]));
 for(NSString *name in @[@"setBodySelection:",@"setSelectedWeaponIndex:"])DH(selection,name,KDGSelectionInteger,"v",(@[@"q"]));
 for(NSString *name in @[@"MainViewController",@"LoginViewController",@"KernalIOSCenterController",@"KIDEditor"]){Class cls=NSClassFromString(name);DH(cls,@"viewDidAppear:",KDGControllerAppear,"v",(@[@"B"]));DH(cls,@"viewDidDisappear:",KDGControllerDisappear,"v",(@[@"B"]));}
 DH(UIApplication.class,@"sendAction:to:from:forEvent:",KDGSendAction,"B",(@[@":",@"@",@"@",@"@"]));DH(UIApplication.class,@"sendEvent:",KDGSendEvent,"v",(@[@"@"]));
#undef DH
 complete=hooked==expected;NSString *key=[NSString stringWithFormat:@"%lu/%lu",(unsigned long)hooked,(unsigned long)expected];if(![reported containsObject:key]){[reported addObject:key];KDGEvent(@"diagnostics.hook",hooked==expected?@"info":@"warning",@{@"hooked":@(hooked),@"expected_hooks":@(expected)});}
 if(!ui){ui=YES;
  [NSNotificationCenter.defaultCenter addObserverForName:UITextFieldTextDidBeginEditingNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){UITextField *f=n.object;NSString *screen=KDGScreen(f);if(screen)KDGEvent(@"input.change",@"info",@{@"field":@"redacted",@"redacted":@1,@"screen":screen,@"phase":@"start"});}];
  [NSNotificationCenter.defaultCenter addObserverForName:UITextFieldTextDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){UITextField *f=n.object;NSString *screen=KDGScreen(f);if(!screen)return;NSMutableDictionary *a=[@{@"field":@"redacted",@"redacted":@1,@"screen":screen,@"phase":@"request"}mutableCopy];if([screen isEqual:@"KIDEditor"]&&!f.secureTextEntry){a[@"field"]=@"player_id";a[@"length"]=@(f.text.length);a[@"valid"]=@([f.text rangeOfString:@"^[1-9][0-9]{0,19}$"options:NSRegularExpressionSearch].location!=NSNotFound?1:0);}KDGEvent(@"input.change",@"info",a);}];
  [NSNotificationCenter.defaultCenter addObserverForName:UITextFieldTextDidEndEditingNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){UITextField *f=n.object;NSString *screen=KDGScreen(f);if(screen)KDGEvent(@"input.change",@"info",@{@"field":@"redacted",@"redacted":@1,@"screen":screen,@"phase":@"finish"});}];
 }
}

static void KDGNetworkResultNamed(NSString *area,NSString *method,NSError *error,NSInteger status,NSUInteger bytes,NSTimeInterval duration,NSString *fallback){
 NSMutableDictionary *a=[@{@"area":area,@"status":@(status),@"bytes":@(bytes),@"duration_ms":@((long long)(MAX(0,duration)*1000)),@"outcome":!error&&status>=200&&status<400&&!fallback?@"ok":@"failed"}mutableCopy];if(method)a[@"method"]=method;if(error)[a addEntriesFromDictionary:KDGErrorAttrs(error)];else if(fallback)a[@"cause_code"]=fallback;else if(status>=400)a[@"cause_code"]=@"HTTP_ERROR";KDGEvent(@"network.result",[a[@"outcome"]isEqual:@"ok"]?@"info":@"error",a);
}
static void KDGNetworkResult(NSString *area,NSError *error,NSInteger status,NSUInteger bytes,NSTimeInterval duration,NSString *fallback){KDGNetworkResultNamed(area,nil,error,status,bytes,duration,fallback);}
static void KDGRecordMetrics(NSURLSessionTask *task,NSURLSessionTaskMetrics *metrics,NSString *area){
 NSMutableDictionary *a=[@{@"area":area,@"task_id":@(task.taskIdentifier),@"redirect_count":@(metrics.redirectCount),@"count":@(metrics.transactionMetrics.count),@"fetch_ms":@((long long)(metrics.taskInterval.duration*1000))}mutableCopy];
 NSURLSessionTaskTransactionMetrics *m=metrics.transactionMetrics.lastObject;if(m){a[@"reused_connection"]=@(m.reusedConnection?1:0);NSString *protocol=m.networkProtocolName.lowercaseString;a[@"network_protocol"]=protocol&&[@[@"h2",@"h3",@"http/1.1",@"http/1.0"]containsObject:protocol]?protocol:@"unknown";
  for(NSArray *row in @[@[@"dns_ms",m.domainLookupStartDate?:NSNull.null,m.domainLookupEndDate?:NSNull.null],@[@"connect_ms",m.connectStartDate?:NSNull.null,m.connectEndDate?:NSNull.null],@[@"tls_ms",m.secureConnectionStartDate?:NSNull.null,m.secureConnectionEndDate?:NSNull.null],@[@"request_ms",m.requestStartDate?:NSNull.null,m.requestEndDate?:NSNull.null],@[@"response_ms",m.responseStartDate?:NSNull.null,m.responseEndDate?:NSNull.null]])if([row[1]isKindOfClass:NSDate.class]&&[row[2]isKindOfClass:NSDate.class]){NSTimeInterval span=[row[2]timeIntervalSinceDate:row[1]];if(isfinite(span)&&span>=0)a[row[0]]=@((long long)(span*1000));}
 }KDGEvent(@"network.metrics",@"info",a);
}
// Only our own web view's main frame is accepted. No text, values or DOM HTML.
@interface KDGWebProxy:NSObject<WKScriptMessageHandler>
@property(nonatomic,weak)WKWebView *web;
@end
@implementation KDGWebProxy
-(void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message{
 if(message.webView!=self.web||!message.frameInfo.mainFrame||![message.frameInfo.securityOrigin.protocol isEqual:@"https"]||![message.frameInfo.securityOrigin.host isEqual:@"kernal-recargas.breiner14ramirez.workers.dev"])return;
 id b=message.body;if(![b isKindOfClass:NSDictionary.class]||[b count]>4)return;
 if([b[@"kind"]isEqual:@"click"]&&[@[@"BUTTON",@"A",@"INPUT",@"SELECT"]containsObject:b[@"control"]]&&[@[@"confirm",@"cancel",@"retry",@"lookup",@"game",@"other"]containsObject:b[@"action"]]){KDGEvent(@"ui.control",@"info",@{@"area":@"recargas",@"control":b[@"control"],@"method":b[@"action"],@"source":@"web",@"phase":@"request"});}
 else if([b[@"kind"]isEqual:@"input"])KDGEvent(@"input.change",@"info",@{@"area":@"recargas",@"source":@"web",@"field":@"redacted",@"redacted":@1});
 else if([b[@"kind"]isEqual:@"error"])KDGEvent(@"recargas.result",@"error",@{@"cause_code":@"JS_ERROR",@"source":@"web",@"area":@"recargas"});
}
@end
static const void *KDGWebKey=&KDGWebKey;
static void KDGAttachWebDiagnostics(WKWebView *web){
 if(!web||objc_getAssociatedObject(web,KDGWebKey))return;KDGWebProxy *proxy=KDGWebProxy.new;proxy.web=web;objc_setAssociatedObject(web,KDGWebKey,proxy,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
 NSString *js=@"(()=>{if(window.__kernalDiagV2)return;window.__kernalDiagV2=true;const send=v=>{try{window.webkit.messageHandlers.kernalDiagnosticsV2.postMessage(v)}catch{}};document.addEventListener('click',e=>{const t=e.target instanceof Element?e.target.closest('button,a,input,select'):null;if(!t)return;const s=(t.textContent||'').trim().toLowerCase();const a=s==='confirmar'||s==='confirmar recarga'?'confirm':s==='cancelar'?'cancel':s==='reintentar'?'retry':s==='consultar id'||s==='verificar cuenta'?'lookup':['free fire','mobile legends','pubg mobile','blood strike'].includes(s)?'game':'other';send({kind:'click',control:t.tagName,action:a})},true);document.addEventListener('input',()=>send({kind:'input'}),true);window.addEventListener('error',()=>send({kind:'error'}));window.addEventListener('unhandledrejection',()=>send({kind:'error'}));})()";
 WKUserContentController *c=web.configuration.userContentController;[c addScriptMessageHandler:proxy name:@"kernalDiagnosticsV2"];[c addUserScript:[[WKUserScript alloc]initWithSource:js injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];
}
static void KDGDetachWebDiagnostics(WKWebView *web){if(!objc_getAssociatedObject(web,KDGWebKey))return;[web.configuration.userContentController removeScriptMessageHandlerForName:@"kernalDiagnosticsV2"];objc_setAssociatedObject(web,KDGWebKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
