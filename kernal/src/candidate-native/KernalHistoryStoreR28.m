#import <Foundation/Foundation.h>
#import <CommonCrypto/CommonDigest.h>
#import <sqlite3.h>
#import <math.h>
// Private append-only observations and content-addressed presentations. All DB
// calls run on KHQueue, never in layout/timer callbacks. No license/session data.
static NSString *KHOwner,*KHLicense,*KHRegion;
static NSUInteger KHEpoch;
static dispatch_queue_t KHQueue(void){static dispatch_queue_t q;static dispatch_once_t once;dispatch_once(&once,^{q=dispatch_queue_create("com.kernal.history.r23",DISPATCH_QUEUE_SERIAL);});return q;}
static BOOL KHUID(id v){return [v isKindOfClass:NSString.class]&&[v length]>0&&[v length]<=20&&[v longLongValue]>0&&[v rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet].location==NSNotFound;}
static BOOL KHHex(id v){return [v isKindOfClass:NSString.class]&&[v length]==64&&[v rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"].invertedSet].location==NSNotFound;}
static BOOL KHReg(id v){return [v isKindOfClass:NSString.class]&&[v length]>=2&&[v length]<=8&&[v rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZ"].invertedSet].location==NSNotFound;}
static NSNumber *KHCount(id v){if(![v isKindOfClass:NSNumber.class]||CFGetTypeID((__bridge CFTypeRef)v)==CFBooleanGetTypeID())return nil;double n=[v doubleValue];return isfinite(n)&&n>=0&&n<=2000000000&&floor(n)==n?v:nil;}
static NSString *KHHash(NSData *data){if(!data)return nil;unsigned char hash[CC_SHA256_DIGEST_LENGTH];CC_SHA256(data.bytes,(CC_LONG)data.length,hash);NSMutableString *s=NSMutableString.new;for(int i=0;i<32;i++)[s appendFormat:@"%02x",hash[i]];return s;}
static NSString *KHScope(NSString *owner,NSString *license){return KHHex(owner)&&KHHex(license)?KHHash([[owner stringByAppendingString:license]dataUsingEncoding:NSUTF8StringEncoding]):nil;}
static NSString *KHCurrentScope(void){return KHScope(KHOwner,KHLicense);}
static NSURL *KHDirectory(void){return [[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"KernalHistoryR23" isDirectory:YES];}
static BOOL KHSafe(NSURL *u,BOOL directory){NSNumber *link=nil,*kind=nil;if(![u getResourceValue:&link forKey:NSURLIsSymbolicLinkKey error:nil]||link.boolValue)return NO;return [u getResourceValue:&kind forKey:directory?NSURLIsDirectoryKey:NSURLIsRegularFileKey error:nil]&&kind.boolValue;}
static void KHProtect(void){NSFileManager *fm=NSFileManager.defaultManager;NSURL *dir=KHDirectory();[dir setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];for(NSString *name in @[@"history.sqlite3",@"history.sqlite3-wal",@"history.sqlite3-shm"]){NSURL *u=[dir URLByAppendingPathComponent:name];if(KHSafe(u,NO)){[fm setAttributes:@{NSFilePosixPermissions:@0600,NSFileProtectionKey:NSFileProtectionComplete}ofItemAtPath:u.path error:nil];[u setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];}}}
static BOOL KHSQL(sqlite3 *db,const char *sql){return sqlite3_exec(db,sql,NULL,NULL,NULL)==SQLITE_OK;}
static sqlite3 *KHOpen(void){
    if(NSThread.isMainThread)return NULL;
    NSFileManager *fm=NSFileManager.defaultManager;NSURL *dir=KHDirectory();
    if([fm fileExistsAtPath:dir.path]&&!KHSafe(dir,YES))return NULL;
    if(![fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:@{NSFileProtectionKey:NSFileProtectionComplete,NSFilePosixPermissions:@0700}error:nil])return NULL;
    for(NSString *name in @[@"history.sqlite3",@"history.sqlite3-wal",@"history.sqlite3-shm"]){NSURL *u=[dir URLByAppendingPathComponent:name];if([fm fileExistsAtPath:u.path]&&!KHSafe(u,NO))return NULL;}
    sqlite3 *db=NULL;NSURL *file=[dir URLByAppendingPathComponent:@"history.sqlite3"];
    if(sqlite3_open_v2(file.path.UTF8String,&db,SQLITE_OPEN_READWRITE|SQLITE_OPEN_CREATE|SQLITE_OPEN_FULLMUTEX,NULL)!=SQLITE_OK){if(db)sqlite3_close(db);return NULL;}
    sqlite3_busy_timeout(db,1500);sqlite3_limit(db,SQLITE_LIMIT_LENGTH,20000000);
    const char *ddl="PRAGMA journal_mode=WAL;PRAGMA synchronous=FULL;PRAGMA foreign_keys=ON;"
      "CREATE TABLE IF NOT EXISTS accounts(scope TEXT NOT NULL,uid TEXT NOT NULL,region TEXT NOT NULL,profile BLOB NOT NULL,read_at REAL NOT NULL,PRIMARY KEY(scope,uid,region));"
      "CREATE TABLE IF NOT EXISTS observations(id INTEGER PRIMARY KEY,scope TEXT NOT NULL,uid TEXT NOT NULL,region TEXT NOT NULL,fingerprint TEXT NOT NULL,profile BLOB NOT NULL,read_at REAL NOT NULL,UNIQUE(scope,uid,region,fingerprint));"
      "CREATE TABLE IF NOT EXISTS readings(id INTEGER PRIMARY KEY,scope TEXT NOT NULL,uid TEXT NOT NULL,region TEXT NOT NULL,mode TEXT NOT NULL,stamp REAL NOT NULL,fingerprint TEXT NOT NULL,payload BLOB NOT NULL,read_at REAL NOT NULL,UNIQUE(scope,uid,region,mode,stamp,fingerprint));"
      "CREATE INDEX IF NOT EXISTS readings_lookup ON readings(scope,uid,region,mode,stamp DESC,id DESC);"
      "CREATE TABLE IF NOT EXISTS presentations(scope TEXT NOT NULL,uid TEXT NOT NULL,region TEXT NOT NULL,sha TEXT NOT NULL,snapshot BLOB NOT NULL,saved REAL NOT NULL,PRIMARY KEY(scope,uid,region,sha));"
      "CREATE INDEX IF NOT EXISTS presentations_lookup ON presentations(scope,uid,region,saved DESC);"
      "CREATE TABLE IF NOT EXISTS profile_visits(scope TEXT NOT NULL,uid TEXT NOT NULL,region TEXT NOT NULL,read_at REAL NOT NULL,PRIMARY KEY(scope,uid,region,read_at));"
      "CREATE INDEX IF NOT EXISTS observations_time ON observations(scope,uid,region,read_at);";
    if(!KHSQL(db,ddl)){sqlite3_close(db);return NULL;}KHProtect();return db;
}
static NSData *KHEncode(id object){return object?[NSPropertyListSerialization dataWithPropertyList:object format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil]:nil;}
static id KHDecode(sqlite3_stmt *s,int col,NSUInteger maximum){int n=sqlite3_column_bytes(s,col);if(n<1||(NSUInteger)n>maximum)return nil;NSData *data=[NSData dataWithBytes:sqlite3_column_blob(s,col) length:n];return [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:nil error:nil];}
static BOOL KHBind(sqlite3_stmt *s,int i,id value){if([value isKindOfClass:NSString.class])return sqlite3_bind_text(s,i,[value UTF8String],-1,SQLITE_TRANSIENT)==SQLITE_OK;if([value isKindOfClass:NSData.class])return sqlite3_bind_blob(s,i,[value bytes],(int)[value length],SQLITE_TRANSIENT)==SQLITE_OK;if([value isKindOfClass:NSNumber.class])return sqlite3_bind_double(s,i,[value doubleValue])==SQLITE_OK;return NO;}
static sqlite3_stmt *KHStatement(sqlite3 *db,const char *sql,NSArray *args){sqlite3_stmt *s=NULL;if(sqlite3_prepare_v2(db,sql,-1,&s,NULL)!=SQLITE_OK)return NULL;for(NSUInteger i=0;i<args.count;i++)if(!KHBind(s,(int)i+1,args[i])){sqlite3_finalize(s);return NULL;}return s;}
static BOOL KHRun(sqlite3 *db,const char *sql,NSArray *args){sqlite3_stmt *s=KHStatement(db,sql,args);if(!s)return NO;BOOL ok=sqlite3_step(s)==SQLITE_DONE;sqlite3_finalize(s);return ok;}
static NSDictionary *KHReadAccount(sqlite3 *db,NSString *scope,NSString *uid,NSString *region){sqlite3_stmt *s=KHStatement(db,"SELECT profile FROM accounts WHERE scope=? AND uid=? AND region=?",@[scope,uid,region]);if(!s)return nil;id result=sqlite3_step(s)==SQLITE_ROW?KHDecode(s,0,32768):nil;sqlite3_finalize(s);return [result isKindOfClass:NSDictionary.class]?result:nil;}
static NSDictionary *KHModeClean(id source){
    if(![source isKindOfClass:NSDictionary.class])return @{};NSMutableDictionary *out=NSMutableDictionary.new;
    for(NSString *key in @[@"gamesplayed",@"wins",@"kills",@"deaths",@"damage",@"headshotkills",@"headshotcount",@"hitcount",@"mvpcount",@"triplekills",@"fourkills",@"survivaltime",@"headshots",@"knockdowns",@"revivals",@"assists",@"distancetravelled",@"highestkills",@"knockdown",@"pickups",@"revives",@"roadkills",@"topntimes",@"updatedAt"]){NSNumber *n=KHCount(source[key]);if(n)out[key]=n;}return out;
}
static NSDictionary *KHProfile(id event){
    if(![event isKindOfClass:NSDictionary.class]||!KHUID(event[@"uid"])||!KHReg(event[@"region"]))return nil;
    NSString *name=[event[@"name"]isKindOfClass:NSString.class]?event[@"name"]:@"";if(name.length>80)return nil;
    NSDictionary *source=[event[@"stats"]isKindOfClass:NSDictionary.class]?event[@"stats"]:@{};NSMutableDictionary *stats=NSMutableDictionary.new;
    for(NSString *key in @[@"level",@"liked",@"rank",@"csRank",@"rankingPoints",@"csRankingPoints",@"clanLevel",@"memberNum",@"capacity",@"accountStatusCheckedAt"]){NSNumber *n=KHCount(source[key]);if(n)stats[key]=n;}
    for(NSString *key in @[@"clanName",@"releaseVersion"]){NSString *v=source[key];if([v isKindOfClass:NSString.class]&&v.length<=( [key isEqual:@"clanName"]?48:24))stats[key]=v;}
    if([@[@"updating",@"complete",@"partial",@"unavailable"]containsObject:source[@"refreshState"]?:@""])stats[@"refreshState"]=source[@"refreshState"];
    if([@[@"Sin ban reportado",@"Ban reportado"]containsObject:source[@"accountStatus"]?:@""])stats[@"accountStatus"]=source[@"accountStatus"];
    for(NSString *key in @[@"accountStatusCached",@"csRankedCached",@"brRankedCached"])if([source[key]isEqual:@YES])stats[key]=@YES;
    if([source[@"csRanked"]isKindOfClass:NSDictionary.class])stats[@"csRanked"]=KHModeClean(source[@"csRanked"]);
    for(NSString *key in @[@"modes",@"brRanked"]){NSDictionary *raw=source[key];if(![raw isKindOfClass:NSDictionary.class])continue;NSDictionary *modes=[key isEqual:@"modes"]?raw:raw[@"modes"];if(![modes isKindOfClass:NSDictionary.class])continue;NSMutableDictionary *clean=NSMutableDictionary.new;for(NSString *mode in @[@"solo",@"duo",@"squad"])if([modes[mode]isKindOfClass:NSDictionary.class])clean[mode]=KHModeClean(modes[mode]);if([key isEqual:@"modes"])stats[key]=clean;else{NSMutableDictionary *br=[@{@"modes":clean}mutableCopy];NSNumber *n=KHCount(raw[@"updatedAt"]);if(n)br[@"updatedAt"]=n;stats[key]=br;}}
    NSDictionary *profile=@{@"uid":event[@"uid"],@"name":name,@"region":event[@"region"],@"stats":stats};NSData *encoded=KHEncode(profile);return encoded&&encoded.length<=32768?profile:nil;
}
static NSDictionary *KHMerge(NSDictionary *incoming,NSDictionary *previous,NSTimeInterval observed,BOOL live){
    NSMutableDictionary *stats=[incoming[@"stats"]mutableCopy];NSDictionary *old=previous[@"stats"];
    for(NSString *key in @[@"csRanked",@"brRanked"]){NSDictionary *row=stats[key];if(!KHCount(row[@"updatedAt"])&&KHCount(old[key][@"updatedAt"])){stats[key]=old[key];stats[[key stringByAppendingString:@"Cached"]]=@YES;}}
    BOOL known=[@[@"Sin ban reportado",@"Ban reportado"]containsObject:stats[@"accountStatus"]?:@""];
    if(known){
        if(!KHCount(stats[@"accountStatusCheckedAt"]))stats[@"accountStatusCheckedAt"]=@((long long)observed);
        if(!live)stats[@"accountStatusCached"]=@YES;
    }else if([@[@"Sin ban reportado",@"Ban reportado"]containsObject:old[@"accountStatus"]?:@""]){
        stats[@"accountStatus"]=old[@"accountStatus"];if(old[@"accountStatusCheckedAt"])stats[@"accountStatusCheckedAt"]=old[@"accountStatusCheckedAt"];stats[@"accountStatusCached"]=@YES;
    }
    NSMutableDictionary *result=incoming.mutableCopy;result[@"stats"]=stats;return result;
}
static NSDictionary *KHIngestDB(sqlite3 *db,NSString *scope,NSDictionary *input,NSTimeInterval observed,BOOL live){
    NSDictionary *clean=KHProfile(input);if(!KHHex(scope)||!clean||!isfinite(observed)||observed<1577836800)return nil;
    NSString *uid=clean[@"uid"],*region=clean[@"region"];
    NSDictionary *merged=KHMerge(clean,KHReadAccount(db,scope,uid,region),observed,live);NSData *profile=KHEncode(merged);if(!profile||profile.length>32768)return nil;
    NSData *canonical=[NSJSONSerialization dataWithJSONObject:merged options:NSJSONWritingSortedKeys error:nil];NSString *fingerprint=KHHash(canonical);if(!fingerprint)return nil;
    if(!KHRun(db,"INSERT OR IGNORE INTO observations(scope,uid,region,fingerprint,profile,read_at)VALUES(?,?,?,?,?,?)",@[scope,uid,region,fingerprint,profile,@(observed)]))return nil;
    if(!KHRun(db,"INSERT INTO accounts(scope,uid,region,profile,read_at)VALUES(?,?,?,?,?) ON CONFLICT(scope,uid,region) DO UPDATE SET profile=excluded.profile,read_at=excluded.read_at WHERE excluded.read_at>=accounts.read_at",@[scope,uid,region,profile,@(observed)]))return nil;
    if(live&&!KHRun(db,"INSERT OR IGNORE INTO profile_visits(scope,uid,region,read_at)VALUES(?,?,?,?)",@[scope,uid,region,@(observed)]))return nil;
    for(NSString *mode in @[@"DE",@"BR"]){NSString *key=[mode isEqual:@"DE"]?@"csRanked":@"brRanked";NSDictionary *row=merged[@"stats"][key];NSNumber *stamp=KHCount(row[@"updatedAt"]);
        if(!stamp||stamp.doubleValue<1577836800||stamp.doubleValue>observed+30)continue;
        NSData *payload=KHEncode(row);NSData *json=[NSJSONSerialization dataWithJSONObject:row options:NSJSONWritingSortedKeys error:nil];NSString *hash=KHHash(json);
        if(!payload||payload.length>32768||!hash)return nil;
        if(!KHRun(db,"INSERT OR IGNORE INTO readings(scope,uid,region,mode,stamp,fingerprint,payload,read_at)VALUES(?,?,?,?,?,?,?,?)",@[scope,uid,region,mode,stamp,hash,payload,@(observed)]))return nil;
    }return merged;
}
static NSDictionary *KHIngest(NSString *scope,NSDictionary *profile,NSTimeInterval observed,BOOL live){
    sqlite3 *db=KHOpen();if(!db)return nil;NSDictionary *merged=nil;
    if(KHSQL(db,"BEGIN IMMEDIATE")){merged=KHIngestDB(db,scope,profile,observed,live);if(!merged||!KHSQL(db,"COMMIT")){KHSQL(db,"ROLLBACK");merged=nil;}}
    sqlite3_close(db);KHProtect();return merged;
}
static NSArray *KHRows(sqlite3 *db,NSString *scope,NSString *uid,NSString *region,NSString *mode,NSTimeInterval since,int count){
    sqlite3_stmt *s=KHStatement(db,"SELECT payload FROM readings WHERE scope=? AND uid=? AND region=? AND mode=? AND stamp>=? ORDER BY stamp DESC,id DESC LIMIT ?",@[scope,uid,region,mode,@(since),@(count)]);if(!s)return @[];
    NSMutableArray *out=NSMutableArray.new;while(sqlite3_step(s)==SQLITE_ROW){id row=KHDecode(s,0,32768);if([row isKindOfClass:NSDictionary.class])[out addObject:row];}sqlite3_finalize(s);return out;
}
// Sampling bounds DRAWING work only; every stored reading remains in SQLite.
static NSArray *KHChartRows(sqlite3 *db,NSString *scope,NSString *uid,NSString *region,NSString *mode,int limit){
    const char *sql="SELECT payload FROM (SELECT payload,stamp,id,ROW_NUMBER() OVER(ORDER BY stamp,id) AS rn,COUNT(*) OVER() AS cnt FROM readings WHERE scope=? AND uid=? AND region=? AND mode=?) WHERE cnt<=? OR rn=1 OR rn=cnt OR rn%((cnt+?-3)/(?-2))=0 ORDER BY stamp,id";
    sqlite3_stmt *s=KHStatement(db,sql,@[scope,uid,region,mode,@(limit),@(limit),@(limit)]);if(!s)return @[];NSMutableArray *rows=NSMutableArray.new;
    while(sqlite3_step(s)==SQLITE_ROW){id row=KHDecode(s,0,32768);if([row isKindOfClass:NSDictionary.class])[rows addObject:row];}sqlite3_finalize(s);return rows;
}
static NSDictionary *KHActivity(sqlite3 *db,NSString *scope,NSString *uid,NSString *region){
    // A tenure day is 24 hours from this ID's first saved receipt, independent
    // of time zones/DST. Identical API responses still count as a saved visit.
    const char *unionSQL="SELECT read_at AS at FROM observations WHERE scope=? AND uid=? AND region=? UNION ALL SELECT read_at AS at FROM profile_visits WHERE scope=? AND uid=? AND region=? UNION ALL SELECT read_at AS at FROM accounts WHERE scope=? AND uid=? AND region=?";
    NSString *base=[NSString stringWithUTF8String:unionSQL];NSArray *args=@[scope,uid,region,scope,uid,region,scope,uid,region];
    NSString *firstSQL=[@"SELECT MIN(at) FROM (" stringByAppendingFormat:@"%@)",base];sqlite3_stmt *s=KHStatement(db,firstSQL.UTF8String,args);double first=0;if(s&&sqlite3_step(s)==SQLITE_ROW)first=sqlite3_column_double(s,0);if(s)sqlite3_finalize(s);
    if(!isfinite(first)||first<1577836800)return @{};
    NSString *daysSQL=[@"SELECT COUNT(DISTINCT CAST(MAX(0,(at-?)/86400.0) AS INTEGER)) FROM (" stringByAppendingFormat:@"%@)",base];NSMutableArray *bound=[@[@(first)]mutableCopy];[bound addObjectsFromArray:args];
    s=KHStatement(db,daysSQL.UTF8String,bound);long long days=0;if(s&&sqlite3_step(s)==SQLITE_ROW)days=sqlite3_column_int64(s,0);if(s)sqlite3_finalize(s);
    return @{@"firstSeen":@(first),@"savedDayCount":@(days)};
}
static NSDictionary *KHSummary(NSString *scope,NSString *uid,NSString *region){
    if(!KHHex(scope)||!KHUID(uid)||!KHReg(region))return nil;sqlite3 *db=KHOpen();if(!db)return nil;
    NSMutableDictionary *out=[@{@"scope":scope,@"uid":uid,@"region":region}mutableCopy];NSDictionary *profile=KHReadAccount(db,scope,uid,region);if(profile)out[@"profile"]=profile;
    NSMutableDictionary *history=NSMutableDictionary.new,*last=NSMutableDictionary.new,*previous=NSMutableDictionary.new;
    for(NSString *mode in @[@"DE",@"BR"]){NSArray *rows=KHRows(db,scope,uid,region,mode,0,2);if(rows.count)last[mode]=rows[0];if(rows.count>1)previous[mode]=rows[1];history[mode]=KHChartRows(db,scope,uid,region,mode,128);}
    out[@"history"]=history;out[@"last"]=last;out[@"previous"]=previous;
    [out addEntriesFromDictionary:KHActivity(db,scope,uid,region)];
    sqlite3_stmt *s=KHStatement(db,"SELECT COUNT(*) FROM observations WHERE scope=? AND uid=? AND region=?",@[scope,uid,region]);if(s&&sqlite3_step(s)==SQLITE_ROW)out[@"observations"]=@(sqlite3_column_int64(s,0));if(s)sqlite3_finalize(s);
    sqlite3_close(db);return out;
}
static BOOL KHSavePresentation(NSDictionary *snapshot){
    NSString *scope=KHScope(snapshot[@"owner"],snapshot[@"license"]);NSDictionary *profile=KHProfile(snapshot[@"profile"]);NSData *data=KHEncode(snapshot);NSDate *date=snapshot[@"saved"];
    if(!scope||!profile||![profile[@"uid"]isEqual:snapshot[@"uid"]]||!KHHex(snapshot[@"sha256"])||!data||data.length>19000000||![date isKindOfClass:NSDate.class])return NO;
    sqlite3 *db=KHOpen();if(!db)return NO;BOOL ok=NO;
    if(KHSQL(db,"BEGIN IMMEDIATE")){
        // A model/image save is not a new API observation. Seed legacy data
        // only once; normal live profile ingestion precedes this on KHQueue.
        NSDictionary *merged=KHReadAccount(db,scope,profile[@"uid"],profile[@"region"]);
        if(!merged)merged=KHIngestDB(db,scope,profile,date.timeIntervalSince1970,NO);
        ok=merged&&KHRun(db,"INSERT INTO presentations(scope,uid,region,sha,snapshot,saved)VALUES(?,?,?,?,?,?) ON CONFLICT(scope,uid,region,sha) DO UPDATE SET snapshot=excluded.snapshot,saved=excluded.saved WHERE excluded.saved>=presentations.saved",@[scope,snapshot[@"uid"],profile[@"region"],snapshot[@"sha256"],data,@(date.timeIntervalSince1970)]);
        if(!ok||!KHSQL(db,"COMMIT")){KHSQL(db,"ROLLBACK");ok=NO;}
    }sqlite3_close(db);KHProtect();return ok;
}
static NSDictionary *KHReadPresentation(NSString *uid,NSString *owner,NSString *license,NSString *region){
    NSString *scope=KHScope(owner,license);if(!scope||!KHUID(uid)||!KHReg(region))return nil;sqlite3 *db=KHOpen();if(!db)return nil;
    sqlite3_stmt *s=KHStatement(db,"SELECT snapshot FROM presentations WHERE scope=? AND uid=? AND region=? ORDER BY saved DESC LIMIT 1",@[scope,uid,region]);
    id result=s&&sqlite3_step(s)==SQLITE_ROW?KHDecode(s,0,19000000):nil;if(s)sqlite3_finalize(s);sqlite3_close(db);return [result isKindOfClass:NSDictionary.class]?result:nil;
}
