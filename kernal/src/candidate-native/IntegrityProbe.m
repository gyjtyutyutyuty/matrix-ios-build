#import "BundleIntegrity.m"
int main(int argc,char **argv){@autoreleasepool{
    if(argc!=6)return 2;NSString *root=@(argv[1]);NSData *data=[NSData dataWithContentsOfFile:@(argv[2])];NSData *pub=KIBase64(@(argv[3]));
    CFAbsoluteTime start=CFAbsoluteTimeGetCurrent();BOOL reportable=NO;BOOL valid=KIVerifyEx(root,data,pub,[@(argv[4])integerValue],@(argv[5]),&reportable);NSUInteger files=0;NSString *digest=KIDigest(root,&files);
    NSDictionary *report=@{@"valid":@(valid),@"reportable":@(reportable),@"digest":digest?:@"INVALID",@"files":@(files),@"seconds":@(CFAbsoluteTimeGetCurrent()-start)};
    NSData *output=[NSJSONSerialization dataWithJSONObject:report options:0 error:nil];fwrite(output.bytes,1,output.length,stdout);puts("");return 0;
}}
