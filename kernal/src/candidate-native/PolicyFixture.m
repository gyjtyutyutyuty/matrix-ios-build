#import <Foundation/Foundation.h>
#import "UpdatePolicy.m"
static void Check(BOOL ok,NSString *message){if(!ok){fprintf(stderr,"POLICY_FIXTURE_FAIL %s\n",message.UTF8String);exit(1);}}
int main(void){@autoreleasepool{
    NSDictionary *fixture=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@"native-fixtures.json"]options:0 error:nil];
    NSDictionary *config=KUValidateConfig(fixture[@"config"],@"fixture.bundle");NSString *nonce=fixture[@"nonce"];
    Check(config!=nil,@"valid fixture config");
    NSData*(^encoded)(id)=^NSData*(id value){return [NSJSONSerialization dataWithJSONObject:value options:0 error:nil];};
    NSString *root=[NSTemporaryDirectory()stringByAppendingPathComponent:[@"kernal-policy-fixture-"stringByAppendingString:NSUUID.UUID.UUIDString]],*path=[root stringByAppendingPathComponent:@"policy.dat"];
    KUPolicyStore *store=[[KUPolicyStore alloc]initWithConfig:config path:path];NSMutableArray *passed=NSMutableArray.new;
    Check(store.blocked,@"unknown policy blocks first use");[passed addObject:@"first launch requires a verified policy"];
    Check([store accept:encoded(fixture[@"policies"][@"required"])nonce:nonce]&&store.blocked,@"actual worker signature verified");[passed addObject:@"actual Node Worker ECDSA verified by native Security"];
    KUPolicyStore *reopened=[[KUPolicyStore alloc]initWithConfig:config path:path];Check(reopened.blocked&&[reopened.policy[@"mandatory"]boolValue],@"offline mandatory retained");[passed addObject:@"known mandatory policy persists offline and across reopen"];
    for(NSString *name in @[@"wrongClient",@"wrongRevision",@"wrongBundle",@"inconsistent"]){Check(![store accept:encoded(fixture[@"policies"][name])nonce:nonce],@"cross-client or inconsistent policy rejected");}
    [passed addObject:@"client bundle revision and mandatory claims bound"];
    Check(![store accept:encoded(fixture[@"policies"][@"required"])nonce:NSUUID.UUID.UUIDString],@"request nonce bound");[passed addObject:@"stale response nonce rejected"];
    NSMutableDictionary *tampered=[fixture[@"policies"][@"required"]mutableCopy];tampered[@"signature"]=[@"A"stringByPaddingToLength:96 withString:@"A"startingAtIndex:0];Check(![store accept:encoded(tampered)nonce:nonce],@"tampered signature rejected");[passed addObject:@"tampered envelope rejected"];
    Check([store accept:encoded(fixture[@"policies"][@"allowed"])nonce:nonce]&&!store.blocked,@"new signed policy can unlock");[passed addObject:@"newer owner policy can safely clear the block"];
    Check(![store accept:encoded(fixture[@"policies"][@"replay"])nonce:nonce]&&!store.blocked,@"old sequence rejected");[passed addObject:@"old policy replay cannot roll back sequence"];
    Check(![store accept:encoded(fixture[@"policies"][@"equalChanged"])nonce:nonce],@"same sequence cannot change release");[passed addObject:@"same sequence cannot silently replace policy"];
    Check(![store accept:encoded(fixture[@"policies"][@"oldAllowed"])nonce:nonce],@"old network response rejected");
    [encoded(fixture[@"policies"][@"oldAllowed"])writeToFile:path atomically:YES];reopened=[[KUPolicyStore alloc]initWithConfig:config path:path];Check(reopened.blocked,@"offline allowed grace expires");[passed addObject:@"expired allowed cache requires revalidation"];
    [encoded(fixture[@"policies"][@"oldRequired"])writeToFile:path atomically:YES];reopened=[[KUPolicyStore alloc]initWithConfig:config path:path];Check(reopened.blocked,@"mandatory never expires into access");[passed addObject:@"old mandatory cache remains mandatory"];
    NSMutableDictionary *newConfig=config.mutableCopy;newConfig[@"revision"]=@33;reopened=[[KUPolicyStore alloc]initWithConfig:newConfig path:path];Check(reopened.blocked&&!reopened.policy,@"new version ignores prior-version cache");
    Check([reopened accept:encoded(fixture[@"policies"][@"newApp"])nonce:nonce]&&!reopened.blocked,@"actual update releases block");[passed addObject:@"updated installed revision clears block after verified check"];
    NSData *ticketData=encoded(fixture[@"ticket"]);NSDictionary *ticket=KUDecodeEnvelope(ticketData,config,@"ticket",nonce);
    NSURL *manifest=KUManifestURL(ticket,config),*installer=KUInstallerURL(manifest);Check(manifest&&[installer.scheme isEqual:@"itms-services"],@"private native installer target");
    NSURLComponents *parts=[NSURLComponents componentsWithURL:installer resolvingAgainstBaseURL:NO];Check(parts.queryItems.count==2,@"two installer parameters");[passed addObject:@"private manifest produces only system installer URL"];
    NSMutableDictionary *bad=ticket.mutableCopy;bad[@"manifest_url"]=@"https://other.invalid/m/AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA";Check(!KUManifestURL(bad,config),@"foreign installer origin rejected");
    bad=ticket.mutableCopy;bad[@"expires_at"]=@1;Check(!KUManifestURL(bad,config),@"expired installer rejected");[passed addObject:@"foreign or expired installer rejected"];
    for(id value in @[@YES,@0,@(-1),@1.5,@"267"]){NSMutableDictionary *raw=config.mutableCopy;raw[@"client"]=value;Check(!KUValidateConfig(raw,@"fixture.bundle"),@"bad config rejected");}
    Check(!KUValidateConfig(config,@"wrong.bundle"),@"config bundle bound");[passed addObject:@"signed configuration client and bundle validated"];
    NSData *tooBig=[NSMutableData dataWithLength:20000];Check(!KUDecodeEnvelope(tooBig,config,@"policy",nonce),@"payload cap");[passed addObject:@"oversized policy rejected"];
    Check(![store accept:encoded(fixture[@"hmacOnly"])nonce:nonce],@"extracted client credential cannot forge owner signature");[passed addObject:@"legacy HMAC alone cannot authorize policy"];
    Check(![store accept:encoded(fixture[@"wrongSigningKey"])nonce:nonce],@"other signing key rejected");[passed addObject:@"valid signature from another key is rejected"];
    NSMutableDictionary *oldConfig=config.mutableCopy;oldConfig[@"schema"]=@2;Check(!KUValidateConfig(oldConfig,@"fixture.bundle"),@"no downgrade to symmetric policy verification");[passed addObject:@"configuration cannot downgrade to shared-key verification"];
    NSNumber *excluded=nil;Check([[NSURL fileURLWithPath:path]getResourceValue:&excluded forKey:NSURLIsExcludedFromBackupKey error:nil]&&excluded.boolValue,@"policy cache excluded from backups");[passed addObject:@"policy cache is excluded from app backups"];
    NSDictionary *result=@{@"status":@"PASS",@"count":@(passed.count),@"cases":passed,@"real_network_calls":@0};NSData *out=encoded(result);fwrite(out.bytes,1,out.length,stdout);puts("");
    [NSFileManager.defaultManager removeItemAtPath:root error:nil];
}return 0;}
