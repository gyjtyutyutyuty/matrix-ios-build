// Retire only the obsolete Stage53 profile-sync feedback. Leave Save/auth/game
// operation messages and the current native character error/status untouched.
#import <UIKit/UIKit.h>
static BOOL KLLegacySyncText(NSString *text){
 if(![text isKindOfClass:NSString.class])return NO;
 NSString *value=[[text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]stringByFoldingWithOptions:NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch locale:[NSLocale localeWithLocaleIdentifier:@"es"]];
 return [@[@"sincronizando datos",@"sincronizando datos...",@"sincronizando datos…",@"no pudimos actualizar los datos.",@"no pudimos actualizar los datos",@"actualizacion completa"]containsObject:value.lowercaseString];
}
static BOOL KLCardHasLegacyText(UIView *card){
 if([card isKindOfClass:UILabel.class]&&KLLegacySyncText(((UILabel *)card).text))return YES;
 for(UIView *view in card.subviews)if(KLCardHasLegacyText(view))return YES;
 return NO;
}
static void KLPruneLegacySyncFeedback(UIView *host){
 if(!NSThread.isMainThread||!host)return;
 UIView *card=[host viewWithTag:0x46539010];
 if(card&&KLCardHasLegacyText(card)){card.hidden=YES;card.userInteractionEnabled=NO;[card removeFromSuperview];}
}
