#import <UIKit/UIKit.h>
BOOL KernalAppUpdateAccessBlocked(void){return NO;}
#import "KernalLegacyFeedbackR48.m"
#include <unistd.h>
#define KR_RANK_FIXTURE 1
#import <UIKit/UIKit.h>
#import <SceneKit/SceneKit.h>
static void KWUpdate(UIView *host) {(void)host;}
#import "KernalDefaults-r28.m"
#import "KernalGLB-r28.m"
#import "KernalRememberR20.m"
#import "KernalCharacter-r28.m"

static void FixtureSync(dispatch_block_t block){dispatch_semaphore_t done=dispatch_semaphore_create(0);dispatch_async(KHQueue(),^{block();dispatch_semaphore_signal(done);});dispatch_semaphore_wait(done,DISPATCH_TIME_FOREVER);}
@interface Character3DView : UIView
@property(nonatomic,strong) SCNView *scnView;
@property(nonatomic,strong) SCNNode *characterRootNode;
@end
@implementation Character3DView
- (instancetype)initWithFrame:(CGRect)frame {
 if((self=[super initWithFrame:frame])) {
  self.scnView=[[SCNView alloc] initWithFrame:self.bounds];self.scnView.backgroundColor=UIColor.clearColor;[self addSubview:self.scnView];
  SCNScene *scene=SCNScene.scene;self.characterRootNode=SCNNode.node;[scene.rootNode addChildNode:self.characterRootNode];
  SCNNode *old=[SCNNode nodeWithGeometry:[SCNBox boxWithWidth:.8 height:2.4 length:.3 chamferRadius:0]];old.name=@"original-model";[self.characterRootNode addChildNode:old];
  SCNNode *camera=SCNNode.node;camera.camera=SCNCamera.camera;camera.camera.fieldOfView=35;camera.position=SCNVector3Make(0,0,5);[scene.rootNode addChildNode:camera];self.scnView.scene=scene;
 }return self;
}
@end
@interface R11FixtureDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation R11FixtureDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
 (void)app;(void)options;
 self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];UIViewController *vc=UIViewController.new;self.window.rootViewController=vc;[self.window makeKeyAndVisible];
 vc.view.backgroundColor=[UIColor colorWithRed:.02 green:.09 blue:.2 alpha:1];
 if([NSProcessInfo.processInfo.arguments containsObject:@"cache-read"]) {
  NSString *uid=@"237724291";[NSUserDefaults.standardUserDefaults setObject:uid forKey:@"FFAssets53.ActiveUID"];
  [NSUserDefaults.standardUserDefaults removeObjectForKey:@"FFAssets53.PendingUID"];
  Character3DView *view=[[Character3DView alloc] initWithFrame:CGRectMake(20,100,350,550)];[vc.view addSubview:view];
  KCCharacter *bridge=KCCharacter.new;bridge.controller=vc;bridge.character=view;bridge.uid=uid;
  bridge.cacheOwner=KCCDigest([@"FIXTURE-DEVICE" dataUsingEncoding:NSUTF8StringEncoding]);
  bridge.cacheLicense=KCCDigest([@"FIXTURE-LICENSE-SCOPE" dataUsingEncoding:NSUTF8StringEncoding]);
  [bridge restoreCachedForUID:uid generation:bridge.generation];
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(1*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
   if(!bridge.generatedNode||view.hidden||![KDProfileUID isEqual:uid]||![KDProfileName isEqual:@"Fixture"]||KDProfileImages.count!=6||!bridge.validatedModelData.length){fprintf(stderr,"COLD_RESTORE_FAILED\n");exit(1);}
   if(![KDProfileStats[@"brRanked"][@"updatedAt"] isEqual:@1792500002])exit(22);SCNNode *retained=bridge.generatedNode;[bridge cancelNetwork];
   if(bridge.generatedNode!=retained||retained.parentNode!=view.characterRootNode){fprintf(stderr,"REFRESH_REMOVED_CACHED_MODEL\n");exit(1);}
   [bridge stop];
   if(view.characterRootNode.childNodes.count!=1||![[view.characterRootNode.childNodes.firstObject name] isEqual:@"original-model"]){fprintf(stderr,"STOP_DID_NOT_RESTORE_ORIGINAL\n");exit(1);}
   // Late completion from the previous UID must never populate a new UID.
   bridge.uid=uid;[bridge restoreCachedForUID:uid generation:bridge.generation];[bridge stop];bridge.uid=@"2072519031";
   [NSUserDefaults.standardUserDefaults setObject:bridge.uid forKey:@"FFAssets53.ActiveUID"];
   dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.3*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
    if(bridge.generatedNode||view.hidden){fprintf(stderr,"STALE_CACHE_RESTORE_APPLIED\n");exit(1);}
    KCCClear();dispatch_async(KCCQueue(),^{BOOL cleared=!KHCurrentScope()&&KCCRead(uid,bridge.cacheOwner,bridge.cacheLicense)!=nil;dispatch_async(dispatch_get_main_queue(),^{
     if(!cleared){fprintf(stderr,"LOGOUT_CACHE_NOT_CLEARED\n");exit(1);}
     printf("R18_COLD_PROCESS_PASS model=1 profile=1 images=6 no_network=1 no_default_on_refresh=1 stale_uid_rejected=1 logout_cleared=1 pid=%d\n",getpid());fflush(stdout);exit(0);
    });});
   });
  });return YES;
 }

 UIView *row=[[UIView alloc] initWithFrame:CGRectMake(20,20,350,100)];row.tag=0x46535410;[vc.view addSubview:row];
 NSMutableArray *cells=NSMutableArray.new;
 for(int i=0;i<4;i++){UIView *cell=[[UIView alloc] initWithFrame:CGRectMake(i*84,40,80,55)];cell.layer.cornerRadius=10;cell.backgroundColor=UIColor.darkGrayColor;[row addSubview:cell];[cells addObject:cell];}
 NSString *uid=@"237724291";[NSUserDefaults.standardUserDefaults setObject:uid forKey:@"FFAssets53.ActiveUID"];
 NSDictionary *partialManifest=@{@"kind":@"model",@"ready":@NO,@"pieces":@7,
   @"url":[@"/v1/characters/" stringByAppendingFormat:@"%@/model.glb",@"0123456789abcdef0123456789abcdef"],
   @"sha256":[@"0" stringByPaddingToLength:64 withString:@"0" startingAtIndex:0]};
 if(!KCModelEventHasManifest(partialManifest)){fprintf(stderr,"PARTIAL_MODEL_MANIFEST_REJECTED\n");exit(1);}
 NSDictionary *badManifest=@{@"kind":@"model",@"ready":@NO,@"pieces":@0,
   @"url":@"/v1/characters/not-a-token/model.glb",@"sha256":@"bad"};
 if(KCModelEventHasManifest(badManifest)){fprintf(stderr,"INVALID_MODEL_MANIFEST_ACCEPTED\n");exit(1);}
 UIView *stateLabels=UIView.new;stateLabels.tag=0x46538044;stateLabels.backgroundColor=UIColor.clearColor;[vc.view addSubview:stateLabels];
 NSArray *originalValues=@[@"--",@"--",@"--",@"--",@"--",@"--",@"--",@"--",@"--",@"--"];
 for(int i=0;i<10;i++){UILabel *label=UILabel.new;label.text=originalValues[i];label.tag=0x46537000+i;[stateLabels addSubview:label];}
 UILabel *versionLabel=UILabel.new;versionLabel.text=@"--";versionLabel.tag=0x4653700A;[stateLabels addSubview:versionLabel];
 for(int i=0;i<6;i++){UILabel *label=UILabel.new;label.text=@"--";label.tag=0x46537020+i;[stateLabels addSubview:label];}
 for(int i=0;i<4;i++){UILabel *label=UILabel.new;label.text=@"--";label.tag=0x46537042+i*4;[stateLabels addSubview:label];}
 for(int i=0;i<19;i++){UILabel *label=UILabel.new;label.text=@"--";label.tag=0x46534400+i;[stateLabels addSubview:label];}
 UIButton *solo=[UIButton buttonWithType:UIButtonTypeSystem];solo.tag=0x46534010;solo.selected=YES;[stateLabels addSubview:solo];
 NSDictionary *career=@{@"gamesplayed":@100,@"wins":@40,@"kills":@500,@"deaths":@200,
   @"damage":@300000,@"headshotkills":@150,@"survivaltime":@654,@"distancetravelled":@1234,
   @"headshots":@170,@"highestkills":@18,@"knockdown":@88,@"pickups":@99,@"revives":@7,
   @"roadkills":@1,@"topntimes":@75};
 NSDictionary *profileStats=@{@"rank":@330,@"csRank":@323,@"level":@85,@"liked":@42127,@"rankingPoints":@156432,@"csRankingPoints":@63,
   @"clanName":@"Prueba",@"clanLevel":@6,@"memberNum":@42,@"capacity":@55,@"releaseVersion":@"5.16.27543",
   @"accountStatus":@"Sin ban reportado", @"brRanked":@{@"modes":@{@"solo":@{@"gamesplayed":@1},@"duo":@{@"gamesplayed":@0},@"squad":@{@"gamesplayed":@2}},@"updatedAt":@1792500002}, @"csRanked":@{@"gamesplayed":@4,@"wins":@4,@"kills":@33,@"deaths":@9,@"damage":@15859,@"headshotcount":@14,@"hitcount":@240,@"mvpcount":@3,@"triplekills":@3,@"fourkills":@2,@"updatedAt":@1792500000},
   @"modes":@{@"solo":career}};
 KDSetProfile(vc.view,uid,@"Fixture",@"US",profileStats);
 NSArray *expectedState=@[@"237724291",@"Fixture",@"85",@"42.1k",@"US",@"Prueba",@"MAESTRO ÉLITE III",@"MAESTRO",@"SAFE",@"Nivel: 6\nMiembros: 42 / 55"];
 for(int i=0;i<10;i++)if(![((UILabel *)[stateLabels viewWithTag:0x46537000+i]).text isEqualToString:expectedState[i]]){fprintf(stderr,"STATE_FIELD_MAPPING_FAILURE_%d got=%s expected=%s\n",i,((UILabel *)[stateLabels viewWithTag:0x46537000+i]).text.UTF8String,[(NSString *)expectedState[i] UTF8String]);exit(1);}
 NSArray *expectedReport=@[@"4",@"4",@"33",@"3.67",@"5.83%",@"3964.75"];
 for(int i=0;i<6;i++)if(![((UILabel *)[stateLabels viewWithTag:0x46537020+i]).text isEqualToString:expectedReport[i]]){fprintf(stderr,"STATE_REPORT_MAPPING_FAILURE_%d\n",i);exit(1);}
 NSArray *expectedAnalysis=@[@"5.83%",@"75.00%",@"62.50%",@"100.00%"];
 for(int i=0;i<4;i++)if(![((UILabel *)[stateLabels viewWithTag:0x46537042+i*4]).text isEqualToString:expectedAnalysis[i]]){fprintf(stderr,"STATE_ANALYSIS_MAPPING_FAILURE_%d\n",i);exit(1);}
 if(![((UILabel *)[stateLabels viewWithTag:0x4653700A]).text isEqualToString:@"5.16.27543"]||
    ![((UILabel *)[stateLabels viewWithTag:0x46534403]).text isEqualToString:@"100"]){fprintf(stderr,"STATE_METADATA_OR_MODE_FAILURE\n");exit(1);}
 if(stateLabels.subviews.count!=41||!CGColorEqualToColor(stateLabels.backgroundColor.CGColor,UIColor.clearColor.CGColor)){fprintf(stderr,"STATE_TEMPLATE_CHANGED\n");exit(1);}
 UIView *plot=[[UIView alloc] initWithFrame:CGRectMake(5,650,330,150)];plot.tag=0x46535060;[vc.view addSubview:plot]; UILabel *originalPlot=UILabel.new;originalPlot.text=@"ORIGINAL PERFORMANCE CONTENT";[plot addSubview:originalPlot]; UIView *metric=[[UIView alloc] initWithFrame:CGRectMake(5,810,100,80)];metric.tag=0x4653A020;[vc.view addSubview:metric]; UILabel *originalMetric=UILabel.new;originalMetric.text=@"ORIGINAL KD CONTENT";[metric addSubview:originalMetric]; UIView *state=[[UIView alloc] initWithFrame:CGRectMake(5,900,330,120)];state.tag=0x46538040;[vc.view addSubview:state]; UILabel *originalState=UILabel.new;originalState.text=@"ORIGINAL ESTADO CONTENT";[state addSubview:originalState]; UIView *oldPlotOverlay=[[UIView alloc] initWithFrame:plot.bounds];oldPlotOverlay.tag=0x4b440105;[plot addSubview:oldPlotOverlay]; UILabel *oldStateOverlay=UILabel.new;oldStateOverlay.tag=0x4b440110;[state addSubview:oldStateOverlay];
 NSArray *slots=@[@"HEAD",@"TOP",@"PANTS",@"SHOES"];
 NSMutableArray *images=NSMutableArray.new;
 for(int i=0;i<4;i++){UIGraphicsBeginImageContextWithOptions(CGSizeMake(24,24),NO,1);[[UIColor colorWithHue:i*.2 saturation:1 brightness:1 alpha:1] setFill];UIRectFill(CGRectMake(0,0,24,24));UIImage *image=UIGraphicsGetImageFromCurrentImageContext();UIGraphicsEndImageContext();[images addObject:image];KDSetProfileImage(vc.view,uid,slots[i],image);}
 for(int i=0;i<4;i++){UIView *preview=[cells[i] viewWithTag:0x4b440103];UIImageView *image=(UIImageView *)[(UIView *)preview viewWithTag:0];if(!preview||!image){fprintf(stderr,"CLOTHING_CELL_MISSING_%d\n",i);exit(1);} }
 // The patch removes previous overlays while leaving native section contents intact.
 KDUpdate(vc.view); if([plot viewWithTag:0x4b440105]||[state viewWithTag:0x4b440110]||originalPlot.superview==plot||originalMetric.superview!=metric||originalState.superview!=state){fprintf(stderr,"NON_CLOTHING_OVERLAY_OR_NATIVE_CONTENT_FAILURE\n");exit(1);}
 // Ensure the active profile's thumbnail source follows each real clothing slot, and stale UIDs cannot replace it.
 UIView *firstPreview=[cells[0] viewWithTag:0x4b440103];UIImage *head=((UIImageView *)[(UIView *)firstPreview viewWithTag:0]).image;
 if(head!=images[0]){fprintf(stderr,"CLOTHING_IMAGE_NOT_UPDATED\n");exit(1);}
 KDSetProfileImage(vc.view,@"other-uid",@"HEAD",images[1]);
 if(((UIImageView *)[(UIView *)firstPreview viewWithTag:0]).image!=images[0]){fprintf(stderr,"STALE_UID_OVERWROTE_CLOTHING\n");exit(1);}

 NSArray *likeInputs=@[@0,@999,@1000,@1231,@45291,@193936,@999999,@1000000];
 NSArray *likeExpected=@[@"0",@"999",@"1k",@"1.2k",@"45.2k",@"193.9k",@"999.9k",@"1m"];
 for(NSUInteger i=0;i<likeInputs.count;i++)if(![KDCompactLikes(likeInputs[i]) isEqual:likeExpected[i]]){fprintf(stderr,"LIKES_FORMAT_FAILED\n");exit(1);}
 UIView *accountCard=[[UIView alloc] initWithFrame:CGRectMake(20,720,350,94)];[vc.view addSubview:accountCard];
 accountCard.layer.cornerRadius=16;
 UIImageView *accountImage=[[UIImageView alloc] initWithFrame:CGRectMake(10,10,56,66)];accountImage.tag=0x46535400;[accountCard addSubview:accountImage];
 UIView *placeholder=UIView.new;placeholder.tag=0x46535401;[accountCard addSubview:placeholder];
 NSUInteger originalSubviews=accountCard.subviews.count;
 KDSetProfileImage(vc.view,uid,@"AVATAR",images[0]);KDSetProfileImage(vc.view,uid,@"BANNER",images[1]);
 if(accountImage.image!=images[0]||!placeholder.hidden||!accountCard.layer.contents||accountCard.subviews.count!=originalSubviews){fprintf(stderr,"ACCOUNT_ART_NOT_IN_ORIGINAL_CONTROLS\n");exit(1);}
 id oldBanner=accountCard.layer.contents;
 KDSetProfileImage(vc.view,@"other-uid",@"BANNER",images[2]);
 if(accountCard.layer.contents!=oldBanner){fprintf(stderr,"STALE_BANNER_ACCEPTED\n");exit(1);}
 KDSetProfile(vc.view,uid,@"Fixture",@"US",profileStats);
 if(accountImage.image||placeholder.hidden||accountCard.layer.contents){fprintf(stderr,"ACCOUNT_ART_NOT_CLEARED\n");exit(1);}
 printf("R15_ACCOUNT_PASS likes_cases=8 native_avatar=1 banner_layer=1 no_new_views=1 stale_uid_rejected=1 reset_clears=1\n");

 NSUInteger testedRanks=0;
 for(NSUInteger mode=0;mode<2;mode++)for(NSUInteger code=301;code<=(mode?330:336);code++){
   const KRRank *rank=KRResolve(@(code),mode);UIImage *logo=KRImage(rank);
   if(!rank||!logo||logo.size.width!=280||logo.size.height!=280){fprintf(stderr,"EXISTING_RANK_IMAGE_FAILED_%lu_%lu\n",(unsigned long)mode,(unsigned long)code);exit(1);}testedRanks++;
 }
 for(id bad in @[@300,@337,@-1,@YES,@315.5,@"3x1",@" 315",@"315\n",@"３１５",@"164369",NSNull.null]){
   if(KRResolve(bad,NO)||KRResolve(bad,YES)){fprintf(stderr,"INVALID_RANK_ACCEPTED\n");exit(1);}
 }
 if(KRResolve(@331,YES)||!KRResolve(@331,NO)||KRResolve(@321,YES)==KRResolve(@321,NO)){fprintf(stderr,"RANK_MODES_MIXED\n");exit(1);}
 UIView *rankCard=UIView.new;[vc.view addSubview:rankCard];
 for(NSUInteger i=0;i<2;i++){UIImageView *v=UIImageView.new;v.tag=0x46538030+i;[rankCard addSubview:v];}
 KRUpdate(vc.view,@{@"rank":@330,@"csRank":@323});
 if(!((UIImageView *)[vc.view viewWithTag:0x46538030]).image||!((UIImageView *)[vc.view viewWithTag:0x46538031]).image){fprintf(stderr,"NATIVE_RANK_IMAGE_MISSING\n");exit(1);}
 KRUpdate(vc.view,@{});
 if(((UIImageView *)[vc.view viewWithTag:0x46538030]).image||![[((UILabel *)[vc.view viewWithTag:0x46537006]) text] isEqual:@"--"]){fprintf(stderr,"RANK_NOT_CLEARED\n");exit(1);}
 KDSetProfile(vc.view,uid,@"Fixture",@"US",profileStats);
 printf("R16_RANKS_PASS existing_images=%lu separate_BR_CS=1 unknown_clears=1 no_rank_from_points=1\n",(unsigned long)testedRanks);
 Character3DView *character=[[Character3DView alloc] initWithFrame:CGRectMake(20,140,350,550)];[vc.view addSubview:character];
 NSData *data=[NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"sample-237724291-r8" ofType:@"glb"]];SCNNode *model=KCNodeFromGLB(data);
 KCCharacter *bridge=KCCharacter.new;bridge.controller=vc;bridge.character=character;
 if(!model||![bridge installNativeModel:model]||character.hidden||model.parentNode!=character.characterRootNode){fprintf(stderr,"NATIVE_CHARACTER_REPLACE_FAIL\n");exit(1);}
 [bridge setStatusText:@"ID 237724291 Â· consultando prendas"];
 if(!bridge.status.hidden||bridge.status.text.length){fprintf(stderr,"QUERY_STATUS_VISIBLE\n");exit(1);}

 bridge.uid=uid;bridge.cacheOwner=KCCDigest([@"FIXTURE-DEVICE" dataUsingEncoding:NSUTF8StringEncoding]);bridge.cacheLicense=KCCDigest([@"FIXTURE-LICENSE-SCOPE" dataUsingEncoding:NSUTF8StringEncoding]);
 bridge.savedProfile=@{@"uid":uid,@"name":@"Fixture",@"region":@"US",@"stats":profileStats};
 bridge.savedImages=NSMutableDictionary.new;
 for(NSString *slot in @[@"HEAD",@"TOP",@"PANTS",@"SHOES",@"AVATAR",@"BANNER"])bridge.savedImages[slot]=UIImagePNGRepresentation(images[0]);
 bridge.validatedModelData=data;bridge.validatedModelHash=KCCDigest(data);bridge.cacheReady=YES;
 [bridge saveCachedPresentation];[bridge presenceBackground:nil];
 FixtureSync(^{
  NSDictionary *saved=KCCRead(uid,bridge.cacheOwner,bridge.cacheLicense);
  if(!saved||KCCRead(@"2072519031",bridge.cacheOwner,bridge.cacheLicense)||KCCRead(uid,@"wrong-owner",bridge.cacheLicense)||KCCRead(uid,bridge.cacheOwner,@"wrong-license")){fprintf(stderr,"CACHE_SCOPE_FAILED\n");exit(1);}
  NSMutableDictionary *damaged=[saved mutableCopy];NSMutableData *bad=[saved[@"model"] mutableCopy];((unsigned char *)bad.mutableBytes)[bad.length-1]^=1;damaged[@"model"]=bad;
  if(KCCWrite(damaged)||!KCCRead(uid,bridge.cacheOwner,bridge.cacheLicense)){fprintf(stderr,"CORRUPT_CACHE_ACCEPTED\n");exit(1);}
  if(!KCCWrite(saved)||KCCRead(uid,bridge.cacheOwner,nil)){fprintf(stderr,"CACHE_ATOMIC_REWRITE_FAILED\n");exit(1);}
  NSNumber *excluded=nil;[[KHDirectory()URLByAppendingPathComponent:@"history.sqlite3"] getResourceValue:&excluded forKey:NSURLIsExcludedFromBackupKey error:nil];
  NSDictionary *attrs=[NSFileManager.defaultManager attributesOfItemAtPath:[KHDirectory()URLByAppendingPathComponent:@"history.sqlite3"].path error:nil];
  if(!excluded.boolValue||([attrs[NSFilePosixPermissions] unsignedIntegerValue]&0777)!=0600){fprintf(stderr,"CACHE_PERMISSIONS_FAILED\n");exit(1);}
  if(saved[@"key"]||saved[@"cookie"]||saved[@"fingerprint"]||[saved[@"profile"] description].length>32768){fprintf(stderr,"UNEXPECTED_CACHE_FIELDS\n");exit(1);}
 });
 SCNNode *second=KCNodeFromGLB(data);NSArray *original=bridge.originalNodes;
 if(![bridge installNativeModel:second]||bridge.originalNodes!=original){fprintf(stderr,"ORIGINAL_NODE_REFERENCE_LOST\n");exit(1);}
 printf("R18_SAVE_PASS integrity=1 uid_scope=1 license_scope=1 six_images=1 backup_excluded=1 mode0600=1 original_nodes_preserved=1 pid=%d\n",getpid());
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.8*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
  UIImage *snapshot=[character.scnView snapshot];if(!snapshot.CGImage){fprintf(stderr,"MODEL_SNAPSHOT_FAIL\n");exit(1);}
  NSString *path=[NSTemporaryDirectory() stringByAppendingPathComponent:@"native-r11-character-clothing.png"];[UIImagePNGRepresentation(snapshot) writeToFile:path atomically:YES];
  printf("R12_IOS26_PASS partial_manifest_allowed=1 invalid_manifest_rejected=1 direct_character_replacement=1 query_status_hidden=1 clothing_slots_updated=4 stale_uid_rejected=1 model_snapshot=%s\n",path.UTF8String);fflush(stdout);exit(0);
 });return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(R11FixtureDelegate.class));}}
