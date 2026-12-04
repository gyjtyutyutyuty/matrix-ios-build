#import <CommonCrypto/CommonDigest.h>
#import "KernalRanksMap.inc"
static const KRRank *KRResolve(id value,BOOL cs) {
    if(![value isKindOfClass:NSNumber.class] && ![value isKindOfClass:NSString.class])return NULL;
    NSString *raw=[value isKindOfClass:NSString.class]?value:[value stringValue];
    if(raw.length!=3||[raw characterAtIndex:0]!='3')return NULL;
    for(NSUInteger i=1;i<3;i++)if([raw characterAtIndex:i]<'0'||[raw characterAtIndex:i]>'9')return NULL;
    NSInteger code=raw.integerValue;
    if(code<301||code>(cs?330:336))return NULL;
    return cs?&KRCS[code-301]:&KRBR[code-301];
}
static NSData *KRBlob(void) {
    static NSData *blob;static dispatch_once_t once;
    dispatch_once(&once,^{
#ifdef KR_RANK_FIXTURE
        NSString *path=[NSBundle.mainBundle pathForResource:@"rank-library-fixture" ofType:@"bin"];
#else
        NSString *path=[NSBundle.mainBundle pathForResource:@"libFFAssets" ofType:@"dylib" inDirectory:@"Frameworks"];
#endif
        if(!path)return;
        NSData *library=[NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
        if(KRBlobOffset>library.length||KRBlobLength>library.length-KRBlobOffset)return;
        NSData *candidate=[library subdataWithRange:NSMakeRange(KRBlobOffset,KRBlobLength)];
        unsigned char digest[CC_SHA256_DIGEST_LENGTH];CC_SHA256(candidate.bytes,(CC_LONG)candidate.length,digest);
        NSMutableString *hash=NSMutableString.new;for(NSUInteger i=0;i<sizeof(digest);i++)[hash appendFormat:@"%02x",digest[i]];
        if([hash isEqualToString:KRBlobHash])blob=candidate;
    });return blob;
}
static UIImage *KRImage(const KRRank *rank) {
    if(!rank)return nil;
    NSData *blob=KRBlob();if(rank->offset>blob.length||rank->length>blob.length-rank->offset)return nil;
    static NSCache *cache;static dispatch_once_t once;dispatch_once(&once,^{cache=NSCache.new;cache.countLimit=66;});
    NSNumber *key=@(rank->offset);UIImage *image=[cache objectForKey:key];
    if(!image){image=[UIImage imageWithData:[blob subdataWithRange:NSMakeRange(rank->offset,rank->length)]];if(image)[cache setObject:image forKey:key];}
    return image;
}
static void KRUpdate(UIView *host,NSDictionary *stats) {
    for(NSUInteger i=0;i<2;i++) {
        const KRRank *rank=KRResolve(stats[i?@"csRank":@"rank"],i==1);
        UILabel *name=(UILabel *)[host viewWithTag:0x46537006+i];
        UIImageView *emblem=(UIImageView *)[host viewWithTag:0x46538030+i];
        if([name isKindOfClass:UILabel.class]) {
            name.text=rank?[NSString stringWithUTF8String:rank->name]:@"--";
            name.adjustsFontSizeToFitWidth=YES;name.minimumScaleFactor=.55;
            id points=stats[i?@"csRankingPoints":@"rankingPoints"];
            name.accessibilityValue=rank&&[points respondsToSelector:@selector(stringValue)]?[[points stringValue] stringByAppendingString:@" puntos"]:nil;
        }
        if([emblem isKindOfClass:UIImageView.class])emblem.image=KRImage(rank);
    }
}
