// SQLite keeps every queried UID and every distinct validated model hash.
static NSString *KCCDigest(NSData *data){return KHHash(data);}
static dispatch_queue_t KCCQueue(void){return KHQueue();}
// Legacy R18-R22 file is read for one-time, scoped migration; never overwritten.
static NSURL *KCCDirectory(void){return [[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"KernalLastCharacter" isDirectory:YES];}
static NSURL *KCCFile(void){return [KCCDirectory()URLByAppendingPathComponent:@"last.plist"];}
static BOOL KCCSafeFile(NSURL *url,BOOL dir){return KHSafe(url,dir);}
static NSDictionary *KCCProfile(NSDictionary *event){return KHProfile(event);}
static NSDictionary *KCCSnapshot(NSString *uid,NSString *owner,NSString *license,NSDictionary *profile,NSData *model,NSString *hash,NSDictionary *images){
    if(!KHUID(uid)||!KHScope(owner,license)||![profile[@"uid"]isEqual:uid]||![model isKindOfClass:NSData.class]||model.length<28||model.length>12000000||![KHHash(model)isEqual:hash])return nil;
    NSDictionary *clean=KHProfile(profile);if(!clean)return nil;NSMutableDictionary *art=NSMutableDictionary.new;
    for(NSString *key in @[@"HEAD",@"TOP",@"PANTS",@"SHOES",@"AVATAR",@"BANNER"]){NSData *d=images[key];if([d isKindOfClass:NSData.class]&&d.length>=32&&d.length<=1000000)art[key]=d;}
    return @{@"schema":@2,@"uid":uid,@"owner":owner,@"license":license,@"profile":clean,@"model":model,@"sha256":hash,@"images":art,@"saved":NSDate.date};
}
static NSDictionary *KCCValidate(id raw,NSString *uid,NSString *owner,NSString *license){
    if(![raw isKindOfClass:NSDictionary.class]||!KHScope(owner,license)||!([raw[@"schema"]isEqual:@1]||[raw[@"schema"]isEqual:@2])||![raw[@"uid"]isEqual:uid]||![raw[@"owner"]isEqual:owner]||![raw[@"license"]isEqual:license]||![raw[@"saved"]isKindOfClass:NSDate.class]||![raw[@"images"]isKindOfClass:NSDictionary.class])return nil;
    NSDictionary *safe=KCCSnapshot(uid,owner,license,raw[@"profile"],raw[@"model"],raw[@"sha256"],raw[@"images"]);if(!safe)return nil;
    NSMutableDictionary *result=safe.mutableCopy;result[@"saved"]=raw[@"saved"];return result;
}
static BOOL KCCWrite(NSDictionary *snapshot){NSDictionary *safe=KCCValidate(snapshot,snapshot[@"uid"],snapshot[@"owner"],snapshot[@"license"]);return safe&&KHSavePresentation(safe);}
static NSDictionary *KCCReadRegion(NSString *uid,NSString *owner,NSString *license,NSString *region){
    if(!KHUID(uid)||!KHScope(owner,license)||!KHReg(region))return nil;
    NSDictionary *saved=KCCValidate(KHReadPresentation(uid,owner,license,region),uid,owner,license);if(saved)return saved;
    NSURL *file=KCCFile();NSNumber *size=nil;if(!KHSafe(KCCDirectory(),YES)||!KHSafe(file,NO)||![file getResourceValue:&size forKey:NSURLFileSizeKey error:nil]||size.unsignedLongLongValue>19000000)return nil;
    NSData *data=[NSData dataWithContentsOfURL:file options:0 error:nil];if(!data||data.length>19000000)return nil;
    id raw=[NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:nil error:nil];
    saved=KCCValidate(raw,uid,owner,license);if(!saved||![saved[@"profile"][@"region"]isEqual:region])return nil;
    if(!KHSavePresentation(saved))return nil;return saved;
}
static NSDictionary *KCCRead(NSString *uid,NSString *owner,NSString *license){return KCCReadRegion(uid,owner,license,KHReg(KHRegion)?KHRegion:@"US");}
static void KCCClear(void){
    // Logout forgets the credential and active scope, not the owner's history.
    // Reopening requires the same accepted license/device namespace again.
    KHOwner=nil;KHLicense=nil;KHRegion=nil;KHEpoch++;
}
