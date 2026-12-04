#import "UpdatePolicy.m"
#import "KernalRoutesR52.m"
int main(){@autoreleasepool{
    NSData *input=[NSFileHandle.fileHandleWithStandardInput readDataToEndOfFile];NSDictionary *value=[NSJSONSerialization JSONObjectWithData:input options:0 error:nil];
    NSDictionary *config=KUValidateConfig(value[@"config"],@"com.apple.mobile.MobileHouseArrest");
    NSData *envelope=[[NSData alloc]initWithBase64EncodedString:value[@"envelope"]options:0];
    NSDictionary *policy=KUDecodeEnvelope(envelope,config,@"policy",value[@"nonce"]);
    BOOL okay=policy&&KGRConfig(policy[@"global_routes"]);
    if(!okay)return 1;
    NSData *result=[NSJSONSerialization dataWithJSONObject:@{@"status":@"PASS",@"native_apple_ecdsa":@YES,@"global_version":policy[@"global_routes"][@"version"],@"native_route_validation":@YES,@"game_writes":@0}options:0 error:nil];
    puts([[NSString alloc]initWithData:result encoding:NSUTF8StringEncoding].UTF8String);
}}
