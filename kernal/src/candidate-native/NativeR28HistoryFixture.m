#import <UIKit/UIKit.h>
BOOL KernalAppUpdateAccessBlocked(void){return NO;}
#import "KernalLegacyFeedbackR48.m"
#include <unistd.h>
#define KR_RANK_FIXTURE 1
#import <UIKit/UIKit.h>
static void KWUpdate(UIView *host){(void)host;}
#import "KernalDefaults-r28.m"
#import "KernalGLB-r28.m"
#import "KernalRememberR20.m"
#import "KernalCharacter-r28.m"
static void Check(BOOL v,const char *why){if(!v){fprintf(stderr,"R28_HISTORY_FAIL %s\n",why);exit(1);}}
static void FixtureSync(dispatch_block_t block){dispatch_semaphore_t done=dispatch_semaphore_create(0);dispatch_async(KHQueue(),^{block();dispatch_semaphore_signal(done);});dispatch_semaphore_wait(done,DISPATCH_TIME_FOREVER);}
static NSString *Owner(void){return KHHash([@"FIXTURE-DEVICE" dataUsingEncoding:NSUTF8StringEncoding]);}
static NSString *License(void){return KHHash([@"FIXTURE-LICENSE-SCOPE" dataUsingEncoding:NSUTF8StringEncoding]);}
static NSDictionary *Profile(NSString *uid,NSString *region,NSInteger n,NSTimeInterval stamp){
 NSDictionary *cs=@{@"gamesplayed":@(100+n),@"wins":@(50+n),@"kills":@(300+n*2),@"deaths":@100,@"damage":@(100000+n*1000),@"headshotcount":@(20+n),@"hitcount":@(100+n),@"headshotkills":@(70+n),@"mvpcount":@(40+n),@"triplekills":@20,@"fourkills":@10,@"updatedAt":@((long long)stamp)};
 NSMutableDictionary *m=NSMutableDictionary.new;for(NSString *mode in @[@"solo",@"duo",@"squad"])m[mode]=@{@"gamesplayed":@(100+n),@"wins":@20,@"kills":@(300+n),@"deaths":@100,@"damage":@300000,@"headshotkills":@90,@"survivaltime":@60000};
 return @{@"uid":uid,@"region":region,@"name":[@"Fixture-" stringByAppendingString:uid],@"stats":@{@"csRanked":cs,@"brRanked":@{@"modes":m,@"updatedAt":@((long long)stamp)},@"level":@99,@"liked":@(1000+n),@"accountStatus":@"Sin ban reportado",@"releaseVersion":@"OB55"}};
}
static long long Count(sqlite3 *db,const char *sql,NSArray *args){sqlite3_stmt *s=KHStatement(db,sql,args);Check(s!=NULL,"prepare count");Check(sqlite3_step(s)==SQLITE_ROW,"read count");long long n=sqlite3_column_int64(s,0);sqlite3_finalize(s);return n;}
@interface Character3DView:UIView
@property(nonatomic,strong)SCNView *scnView;
@property(nonatomic,strong)SCNNode *characterRootNode;
@end
@implementation Character3DView
-(instancetype)initWithFrame:(CGRect)f{if((self=[super initWithFrame:f])){self.scnView=[[SCNView alloc]initWithFrame:self.bounds];[self addSubview:self.scnView];SCNScene *scene=SCNScene.scene;self.characterRootNode=SCNNode.node;[scene.rootNode addChildNode:self.characterRootNode];SCNNode *old=[SCNNode nodeWithGeometry:[SCNBox boxWithWidth:1 height:2 length:.4 chamferRadius:0]];old.name=@"original-model";[self.characterRootNode addChildNode:old];self.scnView.scene=scene;}return self;}
@end
@interface HistoryDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow *window;
@end
@implementation HistoryDelegate
-(BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts{
 self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];UIViewController *vc=UIViewController.new;self.window.rootViewController=vc;[self.window makeKeyAndVisible];
 NSString *a=@"237724291",*b=@"2072519031",*scope=KHScope(Owner(),License());BOOL cold=[NSProcessInfo.processInfo.arguments containsObject:@"cold"];
 __block NSDictionary *summary;__block NSData *dataA,*dataB;__block NSString *shaA,*shaB;
 FixtureSync(^{
  dataA=[NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"sample-237724291-r8" ofType:@"glb"]];
  dataB=[NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"sample-r28-b" ofType:@"glb"]];shaA=KHHash(dataA);shaB=KHHash(dataB);
  Check(KCNodeFromGLB(dataA)&&KCNodeFromGLB(dataB)&&![shaA isEqual:shaB],"two valid distinct fixture GLBs");
  if(!cold){
   // This fixture owns its isolated app container, never the installed KERNAL DB.
   [NSFileManager.defaultManager removeItemAtURL:KHDirectory() error:nil];[NSFileManager.defaultManager removeItemAtURL:KCCDirectory() error:nil];
   NSTimeInterval now=floor(NSDate.date.timeIntervalSince1970)-600;
   for(int n=0;n<300;n++)Check(KHIngest(scope,Profile(a,@"US",n,now+n),now+n,YES)!=nil,"append all 300 readings");
   summary=KHSummary(scope,a,@"US");Check([summary[@"observations"]intValue]==300,"history not truncated");Check([summary[@"history"][@"DE"]count]<=128&&[summary[@"history"][@"DE"]count]>=2,"bounded chart query only");Check([summary[@"last"][@"DE"][@"gamesplayed"]intValue]==399&&[summary[@"previous"][@"DE"][@"gamesplayed"]intValue]==398,"previous persisted without adding cumulative counters");
   Check(KHIngest(scope,Profile(a,@"US",299,now+299),now+299,YES)!=nil,"duplicate accepted idempotently");Check([KHSummary(scope,a,@"US")[@"observations"]intValue]==300,"duplicate observation dedup");
   NSMutableDictionary *missing=[Profile(a,@"US",300,now+300)mutableCopy];missing[@"stats"]=@{@"liked":@9999};NSDictionary *merged=KHIngest(scope,missing,now+300,YES);
   Check([merged[@"stats"][@"accountStatusCached"]boolValue]&&[merged[@"stats"][@"accountStatus"]isEqual:@"Sin ban reportado"],"missing ban retains verified cached SAFE");Check([merged[@"stats"][@"csRanked"][@"updatedAt"]doubleValue]==now+299,"missing mode preserves source timestamp");
   sqlite3 *db=KHOpen();Check(Count(db,"SELECT COUNT(*) FROM readings WHERE scope=? AND uid=?",@[scope,a])==600,"cache merge adds no fake source readings");
   Check(KHSQL(db,"CREATE TRIGGER fixture_abort BEFORE INSERT ON observations WHEN NEW.uid='99999' BEGIN SELECT RAISE(ABORT,'fixture'); END;"),"install isolated abort");sqlite3_close(db);
   Check(!KHIngest(scope,Profile(@"99999",@"US",1,now),now,YES),"transaction failure surfaced");Check(!KHSummary(scope,@"99999",@"US")[@"profile"],"failed transaction no partial account");db=KHOpen();Check(KHSQL(db,"DROP TRIGGER fixture_abort"),"remove fixture abort");sqlite3_close(db);
   NSMutableDictionary *ban=[Profile(b,@"US",5,now+305)mutableCopy];NSMutableDictionary *st=[ban[@"stats"]mutableCopy];st[@"accountStatus"]=@"Ban reportado";ban[@"stats"]=st;Check(KHIngest(scope,ban,now+305,YES)!=nil,"explicit new BAN");
   Check([KHSummary(scope,b,@"US")[@"profile"][@"stats"][@"accountStatus"]isEqual:@"Ban reportado"],"BAN retained separately");
   Check(!KHSummary(scope,a,@"SAC")[@"profile"]&&!KHSummary(KHScope(Owner(),KHHash([@"other" dataUsingEncoding:NSUTF8StringEncoding])),a,@"US")[@"profile"],"region/license isolation");
   NSMutableDictionary *unknown=[Profile(@"77777",@"US",0,now)mutableCopy];unknown[@"stats"]=@{@"level":@1};Check(KHIngest(scope,unknown,now,YES)!=nil&&!KHSummary(scope,@"77777",@"US")[@"profile"][@"stats"][@"accountStatus"],"unknown never SAFE");
   NSDictionary *sa=KCCSnapshot(a,Owner(),License(),Profile(a,@"US",299,now+299),dataA,shaA,@{}),*sb=KCCSnapshot(b,Owner(),License(),ban,dataB,shaB,@{});
   Check(KCCWrite(sa)&&KCCWrite(sb),"two UID models stored");NSInteger count=[KHSummary(scope,a,@"US")[@"observations"]integerValue];Check(KCCWrite(sa)&&[KHSummary(scope,a,@"US")[@"observations"]integerValue]==count,"model/image redraw not new API observation");
   NSMutableDictionary *bad=sa.mutableCopy;bad[@"model"]=dataB;Check(!KCCWrite(bad)&&[KCCRead(a,Owner(),License())[@"sha256"]isEqual:shaA],"bad hash cannot overwrite good model");Check(!KCCRead(a,Owner(),nil),"cache requires accepted credential scope");
   db=KHOpen();Check(Count(db,"SELECT COUNT(*) FROM presentations",@[])==2,"both characters retained");Check(Count(db,"SELECT COUNT(*) FROM observations WHERE scope=? AND uid=?",@[scope,a])==301,"all observations kept");sqlite3_close(db);
   NSDictionary *attrs=[NSFileManager.defaultManager attributesOfItemAtPath:[KHDirectory()URLByAppendingPathComponent:@"history.sqlite3"].path error:nil];NSNumber *excluded=nil;[KHDirectory() getResourceValue:&excluded forKey:NSURLIsExcludedFromBackupKey error:nil];Check(([attrs[NSFilePosixPermissions]intValue]&0777)==0600&&excluded.boolValue,"private DB backup excluded");
   // 100 real tenure days, gaps, identical snapshots, and pre-R28 data.
   double start=floor(NSDate.date.timeIntervalSince1970)-99*86400-100;
   for(int n=0;n<100;n++)Check(KHIngest(scope,Profile(@"55555",@"US",n,start+n*86400),start+n*86400,YES)!=nil,"100-day source history");
   NSDictionary *hundred=KHSummary(scope,@"55555",@"US");Check([hundred[@"savedDayCount"]intValue]==100&&KHUTenure(hundred,NSDate.date.timeIntervalSince1970)==100,"100 actual saved days and tenure");
   NSArray *all=hundred[@"history"][@"DE"];Check(all.count==100&&[all.firstObject[@"updatedAt"]doubleValue]==start&&[all.lastObject[@"updatedAt"]doubleValue]==start+99*86400,"chart covers day1 through day100 no seven-day cut");
   Check(KHUTenure(hundred,start+86399)==1&&KHUTenure(hundred,start+86400)==2&&KHUTenure(hundred,start+100*86400)==101,"tenure boundaries no cap at100");
   Check(KHIngest(scope,Profile(@"55556",@"US",0,start),start,YES)&&KHIngest(scope,Profile(@"55556",@"US",1,start+99*86400),start+99*86400,YES),"gap visits");NSDictionary *gap=KHSummary(scope,@"55556",@"US");Check([gap[@"savedDayCount"]intValue]==2&&KHUTenure(gap,NSDate.date.timeIntervalSince1970)==100,"elapsed days distinct from days with data");
   double t=NSDate.date.timeIntervalSince1970-2*86400;NSDictionary *identical=KHIngest(scope,Profile(@"55557",@"US",0,t),t,YES);Check(identical&&KHIngest(scope,identical,t+86400,YES),"same payload queried another day");NSDictionary *duplicateDay=KHSummary(scope,@"55557",@"US");Check([duplicateDay[@"savedDayCount"]intValue]==2&&[duplicateDay[@"observations"]intValue]==1&&[duplicateDay[@"history"][@"DE"]count]==1,"visits count saved days without fake statistics");
   Check(KHIngest(scope,Profile(@"55558",@"US",0,t),t,YES)!=nil,"old observation seed");db=KHOpen();Check(KHRun(db,"DELETE FROM profile_visits WHERE scope=? AND uid=?",@[scope,@"55558"]),"fixture simulates R23/R24 receipts absent");Check(KHRun(db,"UPDATE accounts SET read_at=? WHERE scope=? AND uid=?",@[@(t+86400),scope,@"55558"]),"fixture old latest receipt with same statistics");sqlite3_close(db);NSDictionary *legacyDays=KHSummary(scope,@"55558",@"US");Check([legacyDays[@"savedDayCount"]intValue]==2&&[legacyDays[@"firstSeen"]doubleValue]==t&&KHUTenure(legacyDays,NSDate.date.timeIntervalSince1970)==3,"existing first observation and latest account receipt preserved without reset");
   // Legacy migration imports the correct UID, preserving its original time.
   NSDictionary *legacy=KCCSnapshot(@"88888",Owner(),License(),Profile(@"88888",@"US",0,now),dataA,shaA,@{});[NSFileManager.defaultManager createDirectoryAtURL:KCCDirectory() withIntermediateDirectories:YES attributes:nil error:nil];[KHEncode(legacy)writeToURL:KCCFile() atomically:YES];
   Check(KCCRead(@"88888",Owner(),License())!=nil&&[NSFileManager.defaultManager fileExistsAtPath:KCCFile().path],"legacy migration read-only and scoped");
  }
  Check([KHSummary(scope,@"55555",@"US")[@"savedDayCount"]intValue]==100,"100 days persist in new process");
  summary=KHSummary(scope,a,@"US");Check([summary[@"observations"]intValue]==301&&[summary[@"previous"][@"DE"][@"gamesplayed"]intValue]==398,"cold persistent history");
  Check([KCCRead(a,Owner(),License())[@"sha256"]isEqual:shaA]&&[KCCRead(b,Owner(),License())[@"sha256"]isEqual:shaB],"cold multi character persistence");
 });
 [NSUserDefaults.standardUserDefaults removeObjectForKey:@"FFAssets53.PendingUID"];[NSUserDefaults.standardUserDefaults setObject:a forKey:@"FFAssets53.ActiveUID"];
 KHUBind(vc.view,Owner(),License(),@"US",a);KHUSnapshot=summary;NSDictionary *p=summary[@"profile"];KDSetProfile(vc.view,a,p[@"name"],@"US",p[@"stats"]);
 Check([KHUPrevious(@"DE",KDProfileStats[@"csRanked"])[@"gamesplayed"]intValue]==398,"persistent comparison on main");
 Character3DView *view=[[Character3DView alloc]initWithFrame:CGRectMake(10,100,360,600)];[vc.view addSubview:view];KCCharacter *bridge=KCCharacter.new;bridge.controller=vc;bridge.character=view;bridge.uid=a;bridge.cacheOwner=Owner();bridge.cacheLicense=License();
 [bridge restoreCachedForUID:a generation:bridge.generation];
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.7*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
  Check(bridge.generatedNode&&[bridge.validatedModelHash isEqual:shaA]&&[KDProfileUID isEqual:a],"restore A native node");Check([KDProfileStats[@"accountStatusCached"]boolValue],"restored account status labeled cached");SCNNode *node=bridge.generatedNode;[bridge cancelNetwork];Check(bridge.generatedNode==node&&node.parentNode==view.characterRootNode,"refresh keeps cached node");
  [bridge stop];bridge.uid=b;[NSUserDefaults.standardUserDefaults setObject:b forKey:@"FFAssets53.ActiveUID"];KHUBind(vc.view,Owner(),License(),@"US",b);[bridge restoreCachedForUID:b generation:bridge.generation];
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.7*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
   Check(bridge.generatedNode&&[bridge.validatedModelHash isEqual:shaB]&&[KDProfileUID isEqual:b],"restore B native node no A leakage");
   [bridge stop];bridge.uid=a;[NSUserDefaults.standardUserDefaults setObject:a forKey:@"FFAssets53.ActiveUID"];KHUBind(vc.view,Owner(),License(),@"US",a);[bridge restoreCachedForUID:a generation:bridge.generation];
   dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.7*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
    Check(bridge.generatedNode&&[bridge.validatedModelHash isEqual:shaA],"A repeated immediate cache restored");
    [bridge stop];bridge.uid=a;[bridge restoreCachedForUID:a generation:bridge.generation];[bridge stop];bridge.uid=b;[NSUserDefaults.standardUserDefaults setObject:b forKey:@"FFAssets53.ActiveUID"];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.3*NSEC_PER_SEC)),dispatch_get_main_queue(),^{Check(!bridge.generatedNode&&!view.hidden,"late stale model rejected");KCCClear();Check(!KHCurrentScope(),"logout active credentials cleared");dispatch_async(KHQueue(),^{Check(KCCRead(a,Owner(),License())!=nil,"logout preserves scoped durable history");printf("R28_HISTORY_PASS cold=%d observations=301 readings=600 multi_uid=1 region_license_isolation=1 atomic_rollback=1 ban_retention=1 legacy=1 native_models_A_B_A=1 stale_callback_guard=1 logout_preserves=1 pid=%d\n",cold,getpid());fflush(stdout);exit(0);});});
   });
  });
 });return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(HistoryDelegate.class));}}
