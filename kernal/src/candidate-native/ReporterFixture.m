#import "SecurityReporter.m"
static NSInteger Requests;static BOOL Fail;static NSDictionary *LastBody;
static void Check(BOOL ok,NSString *message){if(!ok){fprintf(stderr,"REPORTER_FAIL %s\n",message.UTF8String);exit(1);}}
@interface KSFixtureProtocol:NSURLProtocol @end
@implementation KSFixtureProtocol
+(BOOL)canInitWithRequest:(NSURLRequest *)request{return YES;}
+(NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request{return request;}
-(void)startLoading{
    Requests++;Check([self.request.URL.absoluteString isEqual:@"https://kernal-app-updates.breiner14ramirez.workers.dev/v1/security/report"],@"fixed owner endpoint");
    NSData *input=self.request.HTTPBody;
    if(!input&&self.request.HTTPBodyStream){NSMutableData *bytes=NSMutableData.new;NSInputStream *s=self.request.HTTPBodyStream;[s open];uint8_t b[1024];NSInteger n;while((n=[s read:b maxLength:1024])>0)[bytes appendBytes:b length:n];[s close];input=bytes;}
    LastBody=[NSJSONSerialization JSONObjectWithData:input options:0 error:nil];Check(LastBody.count==4&&[LastBody[@"client"]isEqual:@1000011]&&[LastBody[@"reason"]isEqual:@"INTEGRITY_FAILURE"],@"bounded advisory body");
    Check([[self.request valueForHTTPHeaderField:@"Authorization"]isEqual:[@"Bearer "stringByAppendingString:[@"a"stringByPaddingToLength:43 withString:@"a"startingAtIndex:0]]],@"scoped mobile credential");
    NSDictionary *reply=Fail?@{@"ok":@NO}:@{@"ok":@YES,@"received":@YES,@"event_id":LastBody[@"event_id"]};NSData *data=[NSJSONSerialization dataWithJSONObject:reply options:0 error:nil];
    [self.client URLProtocol:self didReceiveResponse:[[NSHTTPURLResponse alloc]initWithURL:self.request.URL statusCode:Fail?503:200 HTTPVersion:@"HTTP/1.1"headerFields:@{}]cacheStoragePolicy:NSURLCacheStorageNotAllowed];[self.client URLProtocol:self didLoadData:data];[self.client URLProtocolDidFinishLoading:self];
}
-(void)stopLoading{}
@end
static void Drain(KSSecurityReporter *reporter){NSDate *limit=[NSDate dateWithTimeIntervalSinceNow:3];while(reporter.inFlight&&[limit timeIntervalSinceNow]>0)[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];Check(!reporter.inFlight,@"bounded response");}
int main(void){@autoreleasepool{
    NSString *root=[NSTemporaryDirectory()stringByAppendingPathComponent:[@"ks-reporter-fixture-"stringByAppendingString:NSUUID.UUID.UUIDString]],*path=[root stringByAppendingPathComponent:@"outbox.json"];
    KSSecurityReporter *r=[[KSSecurityReporter alloc]initWithPath:path];__block NSTimeInterval now=100000;r.clock=^{return now;};
    NSURLSessionConfiguration *c=NSURLSessionConfiguration.ephemeralSessionConfiguration;c.protocolClasses=@[KSFixtureProtocol.class];r.session=[NSURLSession sessionWithConfiguration:c delegate:r delegateQueue:nil];
    NSDictionary *config=@{@"client":@1000011,@"revision":@46,@"bundleIdentifier":@"fixture.bundle",@"origin":@"https://kernal-app-updates.breiner14ramirez.workers.dev",@"credential":[@"a"stringByPaddingToLength:43 withString:@"a"startingAtIndex:0]};NSMutableArray *cases=NSMutableArray.new;
    [r resolved];Check(![NSFileManager.defaultManager fileExistsAtPath:path]&&Requests==0,@"normal valid installation has no event");[cases addObject:@"valid installation creates no incident"];
    for(NSDictionary *bad in @[@{@"client":@0},@{@"client":@YES},@{@"origin":@"https://attacker.invalid"},@{@"revision":@0},@{@"revision":@1.5},@{@"credential":@"wrong"}]){NSMutableDictionary *cfg=config.mutableCopy;[cfg addEntriesFromDictionary:bad];Check(![r report:cfg bundle:@"fixture.bundle"],@"invalid config no network");}
    Check(Requests==0,@"no invalid request escaped");[cases addObject:@"wrong client origin revision or credential cannot report"];
    Check(![r report:config bundle:@"wrong.bundle"],@"bundle matches actual app");[cases addObject:@"foreign bundle rejected"];
    Check([r report:config bundle:@"fixture.bundle"],@"first attempt");Check([[r read][@"phase"]isEqual:@"attempted"]&&[[r read][@"attempts"]isEqual:@1],@"receipt persisted before callback");[cases addObject:@"receipt durable before request"];
    Check(![r report:config bundle:@"fixture.bundle"],@"no duplicate in flight");Drain(r);Check(Requests==1&&[[r read][@"phase"]isEqual:@"acked"],@"ack recorded");[cases addObject:@"one incident and matching ACK"];
    NSData *stored=[NSData dataWithContentsOfFile:path];NSString *text=[[NSString alloc]initWithData:stored encoding:NSUTF8StringEncoding];Check(![text containsString:config[@"credential"]]&&![text containsString:@"device_udid"]&&![text containsString:@"network_ip"],@"no secrets or device identifiers in receipt");[cases addObject:@"no token IP UDID file paths or content in telemetry receipt"];
    Check([[NSFileManager.defaultManager attributesOfItemAtPath:path error:nil][NSFilePosixPermissions]integerValue]==0600,@"private receipt permissions");NSNumber *excluded;Check([[NSURL fileURLWithPath:path]getResourceValue:&excluded forKey:NSURLIsExcludedFromBackupKey error:nil]&&excluded.boolValue,@"excluded backup");[cases addObject:@"private receipt excluded from backup"];
    Check(![r report:config bundle:@"fixture.bundle"],@"ACK prevents repeats");[cases addObject:@"acknowledged event never resubmits"];
    NSString *first=[r read][@"event_id"];[r resolved];Fail=YES;Check([r report:config bundle:@"fixture.bundle"],@"new failure after a clean validation");Drain(r);Check(![[r read][@"event_id"]isEqual:first],@"new episode new UUID");[cases addObject:@"new failed episode after verified recovery has new UUID"];
    NSString *retry=[r read][@"event_id"];Check(![r report:config bundle:@"fixture.bundle"],@"cooldown");[cases addObject:@"report failure does not flood on repeated checks"];
    now+=601;Check([r report:config bundle:@"fixture.bundle"],@"same retry");Drain(r);Check([[r read][@"event_id"]isEqual:retry],@"reuse event after lost ACK");now+=601;Check([r report:config bundle:@"fixture.bundle"],@"third attempt");Drain(r);now+=601;Check(![r report:config bundle:@"fixture.bundle"],@"three attempts maximum");[cases addObject:@"same durable event reused with at most three bounded retries"];
    [r resolved];Fail=NO;Check([r report:config bundle:@"fixture.bundle"],@"fresh episode");[r resolved];Drain(r);Check([[r read][@"phase"]isEqual:@"resolved"],@"late ACK cannot undo resolution");[cases addObject:@"late response cannot overwrite a clean validation"];
    [@"corrupt"writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];NSInteger before=Requests;Check(![r report:config bundle:@"fixture.bundle"]&&Requests==before,@"malformed receipt fail closed");[cases addObject:@"corrupt receipt cannot create a new identity or overwrite evidence"];
    NSString *link=[root stringByAppendingPathComponent:@"symlink.json"];[NSFileManager.defaultManager createSymbolicLinkAtPath:link withDestinationPath:path error:nil];KSSecurityReporter *linked=[[KSSecurityReporter alloc]initWithPath:link];Check(![linked report:config bundle:@"fixture.bundle"]&&Requests==before,@"symlink rejected");[cases addObject:@"symlink receipt does not modify another file"];
    __block BOOL called=NO;[r URLSession:r.session task:nil willPerformHTTPRedirection:nil newRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:@"https://other.invalid"]]completionHandler:^(NSURLRequest *req){called=YES;Check(!req,@"redirect denied");}];Check(called,@"redirect callback");[cases addObject:@"report redirect rejected"];
    [r.session invalidateAndCancel];NSDictionary *report=@{@"status":@"PASS",@"count":@(cases.count),@"cases":cases,@"real_network_calls":@0,@"deleted_customer_data":@0,@"account_blocks":@0};NSData *out=[NSJSONSerialization dataWithJSONObject:report options:0 error:nil];fwrite(out.bytes,1,out.length,stdout);puts("");
}return 0;}
