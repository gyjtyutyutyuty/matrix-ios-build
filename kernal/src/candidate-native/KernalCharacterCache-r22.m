// Last successful presentation only. Never persists licensing/session secrets.
static NSString *KCCDigest(NSData *data) {
    if(!data)return nil;unsigned char bytes[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes,(CC_LONG)data.length,bytes);
    NSMutableString *text=NSMutableString.new;for(NSUInteger i=0;i<sizeof(bytes);i++)[text appendFormat:@"%02x",bytes[i]];return text;
}
static dispatch_queue_t KCCQueue(void) {
    static dispatch_queue_t queue;static dispatch_once_t once;
    dispatch_once(&once,^{queue=dispatch_queue_create("com.kernal.last-character",DISPATCH_QUEUE_SERIAL);});return queue;
}
static NSURL *KCCDirectory(void) {
    NSURL *base=[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    return [base URLByAppendingPathComponent:@"KernalLastCharacter" isDirectory:YES];
}
static NSURL *KCCFile(void) {return [KCCDirectory() URLByAppendingPathComponent:@"last.plist"];}
static BOOL KCCSafeFile(NSURL *url,BOOL directory) {
    NSNumber *link=nil,*isDirectory=nil,*regular=nil;
    if(![url getResourceValue:&link forKey:NSURLIsSymbolicLinkKey error:nil]||link.boolValue)return NO;
    if(directory)return [url getResourceValue:&isDirectory forKey:NSURLIsDirectoryKey error:nil]&&isDirectory.boolValue;
    return [url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil]&&regular.boolValue;
}
static NSDictionary *KCCProfile(NSDictionary *event) {
    if(![event isKindOfClass:NSDictionary.class]||!KCValidUID(event[@"uid"]))return nil;
    NSString *name=[event[@"name"] isKindOfClass:NSString.class]?event[@"name"]:@"";
    NSString *region=[event[@"region"] isKindOfClass:NSString.class]?event[@"region"]:@"";
    if(name.length>80||region.length>8)return nil;
    NSDictionary *source=[event[@"stats"] isKindOfClass:NSDictionary.class]?event[@"stats"]:@{};
    NSMutableDictionary *stats=NSMutableDictionary.new;
    for(NSString *key in @[@"level",@"liked",@"rank",@"csRank",@"rankingPoints",@"csRankingPoints",@"clanName",@"clanLevel",@"memberNum",@"capacity",@"releaseVersion",@"accountStatus",@"modes",@"csRanked",@"brRanked"])
        if(source[key])stats[key]=source[key];
    NSDictionary *profile=@{@"uid":event[@"uid"],@"name":name,@"region":region,@"stats":stats};
    if(![NSPropertyListSerialization propertyList:profile isValidForFormat:NSPropertyListBinaryFormat_v1_0])return nil;
    NSData *encoded=[NSPropertyListSerialization dataWithPropertyList:profile format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
    return encoded.length<=32768?profile:nil;
}
static NSDictionary *KCCSnapshot(NSString *uid,NSString *owner,NSString *license,NSDictionary *profile,NSData *model,NSString *hash,NSDictionary *images) {
    if(!KCValidUID(uid)||![owner isKindOfClass:NSString.class]||owner.length!=64||license.length!=64||
       ![profile[@"uid"] isEqual:uid]||model.length<28||model.length>12000000||![KCCDigest(model) isEqual:hash])return nil;
    NSDictionary *clean=KCCProfile(profile);if(!clean)return nil;
    NSMutableDictionary *art=NSMutableDictionary.new;
    for(NSString *key in @[@"HEAD",@"TOP",@"PANTS",@"SHOES",@"AVATAR",@"BANNER"]) {
        NSData *data=images[key];if([data isKindOfClass:NSData.class]&&data.length>=32&&data.length<=1000000)art[key]=data;
    }
    return @{@"schema":@1,@"uid":uid,@"owner":owner,@"license":license,@"profile":clean,
             @"model":model,@"sha256":hash,@"images":art,@"saved":NSDate.date};
}
// Runs on the single I/O queue. One atomic, bounded file avoids mixed generations.
static BOOL KCCWrite(NSDictionary *snapshot) {
    if(!snapshot)return NO;
    NSData *data=[NSPropertyListSerialization dataWithPropertyList:snapshot format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
    if(!data||data.length>19000000)return NO;
    NSURL *dir=KCCDirectory();NSFileManager *fm=NSFileManager.defaultManager;
    if([fm fileExistsAtPath:dir.path]&&!KCCSafeFile(dir,YES))return NO;
    if(![fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:@{NSFileProtectionKey:NSFileProtectionComplete,NSFilePosixPermissions:@0700} error:nil])return NO;
    [dir setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    NSURL *file=KCCFile();if([fm fileExistsAtPath:file.path]&&!KCCSafeFile(file,NO))return NO;
    if(![data writeToURL:file options:NSDataWritingAtomic|NSDataWritingFileProtectionComplete error:nil])return NO;
    [fm setAttributes:@{NSFileProtectionKey:NSFileProtectionComplete,NSFilePosixPermissions:@0600} ofItemAtPath:file.path error:nil];
    [file setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];return YES;
}
static NSDictionary *KCCRead(NSString *uid,NSString *owner,NSString *license) {
    NSURL *dir=KCCDirectory(),*file=KCCFile();
    if(!KCCSafeFile(dir,YES)||!KCCSafeFile(file,NO))return nil;
    NSNumber *size=nil;if(![file getResourceValue:&size forKey:NSURLFileSizeKey error:nil]||size.unsignedLongLongValue>19000000)return nil;
    NSData *data=[NSData dataWithContentsOfURL:file options:0 error:nil];if(data.length>19000000)return nil;
    id value=data?[NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:nil error:nil]:nil;
    if(![value isKindOfClass:NSDictionary.class])return nil;
    NSDictionary *d=value;
    if(![d[@"schema"] isEqual:@1]||![d[@"uid"] isEqual:uid]||![d[@"owner"] isEqual:owner]||
       (license.length&&![d[@"license"] isEqual:license])||![d[@"license"] isKindOfClass:NSString.class])return nil;
    if(![d[@"model"] isKindOfClass:NSData.class]||![d[@"sha256"] isKindOfClass:NSString.class]||
       ![d[@"profile"] isKindOfClass:NSDictionary.class]||![d[@"images"] isKindOfClass:NSDictionary.class])return nil;
    return KCCSnapshot(uid,owner,d[@"license"],d[@"profile"],d[@"model"],d[@"sha256"],d[@"images"]);
}
static void KCCClear(void) {
    dispatch_async(KCCQueue(),^{NSURL *dir=KCCDirectory();if(KCCSafeFile(dir,YES)&&KCCSafeFile(KCCFile(),NO))[NSFileManager.defaultManager removeItemAtURL:KCCFile() error:nil];});
}
