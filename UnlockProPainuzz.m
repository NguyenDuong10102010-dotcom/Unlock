//
//  UnlockProPainuzz.m
//  Tweak mở khóa VIP All-Access, 90 gói Pro & Anti-Crash cho Video Star
//  Có popup kích hoạt Monochrome đẹp (chỉ hiện lần đầu)
//  Tương thích: iOS 14.0 – 18.x+ | arm64 & arm64e | Rootless / Rootful / Roothide
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <unistd.h>
#import <sys/sysctl.h>

#define VDS_PREFIX        @"[UnlockProPainuzz] "
#define VdsLog(fmt, ...)  NSLog((VDS_PREFIX fmt), ##__VA_ARGS__)
#define VdsLogOK(fmt, ...)NSLog((VDS_PREFIX @"[OK] " fmt), ##__VA_ARGS__)
#define VdsLogWarn(fmt,...)NSLog((VDS_PREFIX @"[WARN] " fmt), ##__VA_ARGS__)

static int  g_hookCountOK    = 0;
static int  g_hookCountFail  = 0;
static BOOL s_hooksInstalled = NO;

#define kActivatedKey  @"Vds_ProPainuzzActivated"
#define kActivatedDate @"Vds_ProPainuzzActivatedDate"

static BOOL VdsIsActivated(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kActivatedKey];
}
static void VdsSetActivated(void) {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setBool:YES forKey:kActivatedKey];
    [d setObject:[NSDate date] forKey:kActivatedDate];
    [d synchronize];
}

// ============================================================
//  KIỂM TRA PROCESS
// ============================================================
static BOOL VdsIsVideoStarProcess(void) {
    static BOOL s_result = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        char nameBuf[256] = {0};
        int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
        struct kinfo_proc kp; size_t len = sizeof(kp);
        if (sysctl(mib, 4, &kp, &len, NULL, 0) == 0)
            strlcpy(nameBuf, kp.kp_proc.p_comm, sizeof(nameBuf));
        NSString *procName = [NSString stringWithUTF8String:nameBuf];
        NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
        NSArray *allowed = @[
            @"VideoStar", @"Video Star", @"VideoStarPro",
            @"com.frontierdesign.videostar",
            @"com.frontierdesign.videostar.pro",
        ];
        for (NSString *s in allowed) {
            if ([procName localizedCaseInsensitiveContainsString:s] ||
                [bundleID localizedCaseInsensitiveContainsString:s]) {
                s_result = YES; break;
            }
        }
        VdsLog(@"Process=%s BundleID=%@ Match=%d", nameBuf, bundleID, s_result);
    });
    return s_result;
}

// ============================================================
//  SWIZZLE HELPER
// ============================================================
static void VdsSwizzle(Class cls, SEL sel, IMP newImp, const char *types) {
    if (!cls || !sel || !newImp) { g_hookCountFail++; return; }
    @try {
        Method orig = class_getInstanceMethod(cls, sel);
        if (orig) {
            method_setImplementation(orig, newImp);
            g_hookCountOK++;
        } else if (class_addMethod(cls, sel, newImp, types)) {
            g_hookCountOK++;
        } else {
            g_hookCountFail++;
            VdsLogWarn(@"Add method fail: %@ %@", cls, NSStringFromSelector(sel));
        }
    } @catch (NSException *e) {
        g_hookCountFail++;
        VdsLogWarn(@"Swizzle exception %@: %@", NSStringFromSelector(sel), e.reason);
    }
}

// ============================================================
//  1. CLOUDKIT MOCK – chống văng (LUÔN chạy kể cả chưa kích hoạt)
// ============================================================
@interface VdsSafeCKDatabase : NSObject
@end
@implementation VdsSafeCKDatabase
- (void)addOperation:(id)op {}
- (void)performQuery:(id)q inZoneWithID:(id)z completionHandler:(void(^)(NSArray*,NSError*))cb {
    if (cb) dispatch_async(dispatch_get_main_queue(), ^{ cb(@[], nil); });
}
- (void)fetchAllRecordZonesWithCompletionHandler:(void(^)(NSArray*,NSError*))cb {
    if (cb) dispatch_async(dispatch_get_main_queue(), ^{ cb(@[], nil); });
}
- (void)saveRecord:(id)r completionHandler:(void(^)(id,NSError*))cb {
    if (cb) dispatch_async(dispatch_get_main_queue(), ^{ cb(r, nil); });
}
- (NSMethodSignature *)methodSignatureForSelector:(SEL)sel {
    NSMethodSignature *s = [super methodSignatureForSelector:sel];
    return s ?: [NSMethodSignature signatureWithObjCTypes:"@@:"];
}
- (void)forwardInvocation:(NSInvocation *)inv {
    NSMethodSignature *sig = inv.methodSignature;
    if (sig.methodReturnLength == 0) return;
    const char *rt = sig.methodReturnType;
    if (rt[0] == '@') { id v=nil; [inv setReturnValue:&v]; }
    else if (rt[0]=='c'||rt[0]=='B') { BOOL v=NO; [inv setReturnValue:&v]; }
    else if (rt[0]=='q'||rt[0]=='i'||rt[0]=='l') { NSInteger v=0; [inv setReturnValue:&v]; }
    else if (rt[0]=='Q'||rt[0]=='I'||rt[0]=='L') { NSUInteger v=0; [inv setReturnValue:&v]; }
}
@end

@interface VdsSafeCKContainer : NSObject
@end
@implementation VdsSafeCKContainer
+ (id)defaultContainer {
    static VdsSafeCKContainer *i; static dispatch_once_t t;
    dispatch_once(&t, ^{ i = [VdsSafeCKContainer new]; });
    return i;
}
+ (id)containerWithIdentifier:(id)ident { return [self defaultContainer]; }
- (id)publicCloudDatabase  { return [VdsSafeCKDatabase new]; }
- (id)privateCloudDatabase { return [VdsSafeCKDatabase new]; }
- (id)sharedCloudDatabase  { return [VdsSafeCKDatabase new]; }
- (id)databaseWithDatabaseScope:(NSInteger)s { return [VdsSafeCKDatabase new]; }
- (void)accountStatusWithCompletionHandler:(void(^)(NSInteger,NSError*))cb {
    if (cb) dispatch_async(dispatch_get_main_queue(), ^{ cb(1, nil); });
}
- (NSMethodSignature *)methodSignatureForSelector:(SEL)sel {
    NSMethodSignature *s = [super methodSignatureForSelector:sel];
    return s ?: [NSMethodSignature signatureWithObjCTypes:"@@:"];
}
- (void)forwardInvocation:(NSInvocation *)inv {
    NSMethodSignature *sig = inv.methodSignature;
    if (sig.methodReturnLength == 0) return;
    const char *rt = sig.methodReturnType;
    if (rt[0]=='@') { id v=nil; [inv setReturnValue:&v]; }
    else if (rt[0]=='c'||rt[0]=='B') { BOOL v=NO; [inv setReturnValue:&v]; }
    else if (rt[0]=='q'||rt[0]=='i') { NSInteger v=0; [inv setReturnValue:&v]; }
}
@end

static void VdsInstallCloudKitMock(void) {
    Class ck = objc_getClass("CKContainer");
    if (!ck) return;
    @try {
        Method m1 = class_getClassMethod(ck, @selector(defaultContainer));
        Method s1 = class_getClassMethod([VdsSafeCKContainer class], @selector(defaultContainer));
        if (m1 && s1) method_setImplementation(m1, method_getImplementation(s1));
        Method m2 = class_getClassMethod(ck, @selector(containerWithIdentifier:));
        Method s2 = class_getClassMethod([VdsSafeCKContainer class], @selector(containerWithIdentifier:));
        if (m2 && s2) method_setImplementation(m2, method_getImplementation(s2));
        VdsLogOK(@"CloudKit mock đã cài (anti-crash).");
    } @catch (NSException *e) { VdsLogWarn(@"CK mock: %@", e.reason); }
}

// ============================================================
//  2. STUB PRODUCT
// ============================================================
@interface VdsStubProduct : NSObject
@end
@implementation VdsStubProduct
- (BOOL)boolValue { return YES; }
- (BOOL)isPurchased { return YES; }
- (BOOL)purchased { return YES; }
- (BOOL)isOwned { return YES; }
- (BOOL)owned { return YES; }
- (BOOL)isActive { return YES; }
- (NSInteger)productType { return 1; }
- (NSString *)identifier { return @"StubProduct"; }
- (NSString *)productIdentifier { return @"StubProduct"; }
- (NSString *)localizedTitle { return @"Pro Unlocked"; }
- (NSString *)localizedDescription { return @""; }
- (NSString *)priceString { return @""; }
- (NSNumber *)price { return @(0); }
- (NSDate *)expirationDate { return [NSDate dateWithTimeIntervalSince1970:4102444800]; }
- (BOOL)isEqual:(id)other { return YES; }
- (NSUInteger)hash { return 1; }
- (NSMethodSignature *)methodSignatureForSelector:(SEL)sel {
    NSMethodSignature *s = [super methodSignatureForSelector:sel];
    return s ?: [NSMethodSignature signatureWithObjCTypes:"@@:"];
}
- (void)forwardInvocation:(NSInvocation *)inv {
    NSMethodSignature *sig = inv.methodSignature;
    if (sig.methodReturnLength == 0) return;
    const char *rt = sig.methodReturnType;
    if (rt[0]=='@') { id v=@""; [inv setReturnValue:&v]; }
    else if (rt[0]=='c'||rt[0]=='B') { BOOL v=YES; [inv setReturnValue:&v]; }
    else if (rt[0]=='q'||rt[0]=='i') { NSInteger v=1; [inv setReturnValue:&v]; }
    else if (rt[0]=='Q'||rt[0]=='I') { NSUInteger v=1; [inv setReturnValue:&v]; }
}
@end

// ============================================================
//  3. OWNED PRODUCTS DICTIONARY
// ============================================================
@interface VdsOwnedProductsDict : NSDictionary
@end
@implementation VdsOwnedProductsDict {
    NSArray *_keys; VdsStubProduct *_stub;
}
- (instancetype)init {
    self = [super init];
    if (self) {
        _stub = [VdsStubProduct new];
        _keys = @[
            @"AllAccessPass", @"AllAccessPassMonth", @"AllAccessPassYear", @"AllAccessPass3Month",
            @"MonthlyUnlockVS", @"MonthlyUnlockVSWithTrialPeriod",
            @"OneYearUnlockVS", @"OneYearUnlockVSWithTrialPeriod", @"HalfYearUnlockVS",
            @"MultiLayer", @"MultiLayerPlus", @"MultiLayerAdvanced", @"MultiLayerText", @"MultiLayer3D",
            @"3DObjectPack", @"3DTextPack", @"3DShapesPack", @"3DAnimationPack", @"3DLightingPack",
            @"TrackingPack", @"MotionBlurPack", @"AutoTrackingPack", @"FaceTrackingPack",
            @"ColorLab", @"ColorLabPro", @"LUTsPack", @"ColorGradingPack", @"HDRColorPack",
            @"CinemaPack", @"VintageFilmPack", @"RetroVCRPack", @"GlitchPack", @"GlitchProPack",
            @"AudioFilters", @"AudioPitchPack", @"AudioEQPack", @"AudioVisualizerPack",
            @"TransitionPack1", @"TransitionPack2", @"TransitionPack3", @"TransitionPack4",
            @"TransitionPack5", @"TransitionPack6", @"TransitionPack7", @"TransitionPack8",
            @"TransitionPack9", @"TransitionPack10",
            @"WipeTransitions", @"ZoomTransitions", @"SpinTransitions", @"GlitchTransitions",
            @"FluidTransitions",
            @"ParticleLab", @"SmokeAndFirePack", @"SparklePack", @"LaserPack", @"RainAndSnowPack",
            @"DistortionPack", @"MorphPack", @"PixelArtPack", @"CartoonPack", @"ComicPack",
            @"TextAnimPack1", @"TextAnimPack2", @"TextAnimPack3", @"KineticTextPack", @"NeonTextPack",
            @"OverlayPack1", @"OverlayPack2", @"LightLeaksPack", @"LensFlaresPack", @"BokehPack",
            @"KeyframePack", @"CurveKeyframesPack", @"VelocityCurvesPack", @"SpeedRampPack",
            @"GreenScreenPack", @"ChromaKeyPro", @"RotoscopingPack", @"AutoMaskPack", @"ShapeMaskPack",
            @"SoundFXPack1", @"SoundFXPack2", @"BeatSyncPack", @"MusicSyncPro",
            @"PresetPackPro", @"VIPExclusiveFilters", @"ProGraphicsPack", @"TitleToolkit",
            @"BorderEffectsPack",
            @"PurchasedMultiLayer", @"PurchasedClipMix", @"PurchasedMadness",
            @"PurchasedReEffectinator", @"PurchaseClipTransformer", @"PurchaseEffectStyle",
            @"PurchaseVFXAudio", @"PurchasedAdvAS",
            @"BundleUnlocked", @"UnlockedVSP", @"AllAccess",
        ];
    }
    return self;
}
- (NSUInteger)count { return _keys.count; }
- (id)objectForKey:(id)key { return _stub; }
- (id)objectForKeyedSubscript:(id)key { return _stub; }
- (NSEnumerator *)keyEnumerator { return [_keys objectEnumerator]; }
- (BOOL)containsObject:(id)obj { return YES; }
- (id)member:(id)obj { return _stub; }
- (NSArray *)allKeys { return _keys; }
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id __unsafe_unretained [])buffer count:(NSUInteger)len {
    return [_keys countByEnumeratingWithState:state objects:buffer count:len];
}
@end

// ============================================================
//  4. USERDEFAULTS
// ============================================================
static BOOL (*orig_boolForKey)(id, SEL, NSString *) = NULL;
static BOOL VdsHook_boolForKey(id self, SEL _cmd, NSString *key) {
    static NSSet *yesKeys; static dispatch_once_t once;
    dispatch_once(&once, ^{
        yesKeys = [NSSet setWithArray:@[
            @"PurchasedMultiLayer", @"PurchasedAdvAS", @"PurchasedClipMix",
            @"PurchasedMadness", @"PurchasedReEffectinator", @"PurchaseClipTransformer",
            @"PurchaseEffectStyle", @"PurchaseVFXAudio", @"BundleUnlocked",
            @"UnlockedVSP", @"hasOwnedYearProWithTrial", @"hasOwnedMonthProWithTrial",
            @"hasHadTrial", @"WxVds_IsVIPLifetime", @"isBlackPassEnabled",
        ]];
    });
    if ([yesKeys containsObject:key]) return YES;
    if ([key isEqualToString:@"cachedIsPastTrialPeriod"]) return NO;
    if (orig_boolForKey) return orig_boolForKey(self, _cmd, key);
    return NO;
}
static void VdsSeedUserDefaults(void) {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSArray *yes = @[
        @"PurchasedMultiLayer", @"PurchasedAdvAS", @"PurchasedClipMix",
        @"PurchasedMadness", @"PurchasedReEffectinator", @"PurchaseClipTransformer",
        @"PurchaseEffectStyle", @"PurchaseVFXAudio", @"BundleUnlocked",
        @"UnlockedVSP", @"hasOwnedYearProWithTrial", @"hasOwnedMonthProWithTrial",
        @"hasHadTrial", @"WxVds_IsVIPLifetime", @"isBlackPassEnabled",
    ];
    for (NSString *k in yes) [d setBool:YES forKey:k];
    [d setBool:NO forKey:@"cachedIsPastTrialPeriod"];
    [d synchronize];
}

// ============================================================
//  5. STORE MODEL HOOKS
// ============================================================
static BOOL Vds_YES(id s, SEL c)                 { return YES; }
static BOOL Vds_YES1(id s, SEL c, id a)          { return YES; }
static BOOL Vds_YES2(id s, SEL c, id a, BOOL b)  { return YES; }
static BOOL Vds_NO(id s, SEL c)                  { return NO; }
static NSInteger Vds_90(id s, SEL c)             { return 90; }
static NSInteger Vds_CountOwned(id s, SEL c, id a) {
    if ([a isKindOfClass:[NSArray class]]) return [(NSArray *)a count];
    if ([a isKindOfClass:[NSSet class]])   return [(NSSet *)a count];
    return 90;
}
static NSDate *Vds_FarFuture(id s, SEL c, id a) {
    return [NSDate dateWithTimeIntervalSince1970:4102444800];
}
static NSString *Vds_Str1(id s, SEL c)  { return @"2099-12-31T23:59:59Z"; }
static NSString *Vds_Str2(id s, SEL c)  { return @"AllAccessPassYear"; }
static NSString *Vds_Str3(id s, SEL c)  { return @"AllAccessPass"; }
static NSDictionary *Vds_Owned(id s, SEL c) {
    static VdsOwnedProductsDict *d; static dispatch_once_t t;
    dispatch_once(&t, ^{ d = [VdsOwnedProductsDict new]; });
    return d;
}
static NSArray *Vds_OwnedIDs(id s, SEL c) { return [Vds_Owned(s, c) allKeys]; }
static NSArray *Vds_Empty(id s, SEL c) { return @[]; }
static NSDictionary *Vds_EmptyDict(id s, SEL c) { return @{}; }
static id Vds_Nil1(id s, SEL c, id a) { return nil; }
static id Vds_NilDemo(id s, SEL c, id a, id b, BOOL c2) { return nil; }

// ============================================================
//  6. QR CODE
// ============================================================
static BOOL Vds_QRC_Valid(id s, SEL c, id code) { return YES; }
static void Vds_QRC_SetUsed(id s, SEL c, BOOL used) {}

// ============================================================
//  7. POPUP CHẶN LỖI SUBSCRIPTION
// ============================================================
static void (*orig_present)(id, SEL, UIViewController *, BOOL, void(^)(void)) = NULL;
static void Vds_present(UIViewController *self, SEL _cmd, UIViewController *vc,
                        BOOL animated, void(^completion)(void)) {
    if ([vc isKindOfClass:[UIAlertController class]]) {
        UIAlertController *a = (UIAlertController *)vc;
        NSString *t = a.title ?: @""; NSString *m = a.message ?: @"";
        if ([t containsString:@"Subscription Error"] ||
            [t containsString:@"Lỗi gói đăng ký"] ||
            [m containsString:@"subscription options"] ||
            [m containsString:@"tùy chọn gói đăng ký"]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                for (UIView *v in self.view.subviews)
                    if ([v isKindOfClass:[UIActivityIndicatorView class]]) {
                        v.hidden = YES;
                        [(UIActivityIndicatorView *)v stopAnimating];
                    }
            });
            if (completion) completion();
            return;
        }
    }
    if (orig_present) orig_present(self, _cmd, vc, animated, completion);
}

// ============================================================
//  8. SWIFT SUBSCRIPTION CLASSES
// ============================================================
static void Vds_complete1(id s, SEL c, void(^cb)(NSInteger, id)) {
    if (cb) dispatch_async(dispatch_get_main_queue(), ^{ cb(1, nil); });
}
static void Vds_noop(id s, SEL c) {}
static BOOL Vds_False(id s, SEL c) { return NO; }
static void Vds_noopBool(id s, SEL c, BOOL b) {}

// ============================================================
//  9. HÀM CÀI TOÀN BỘ HOOK UNLOCK
// ============================================================
static void VdsInstallAllUnlockHooks(void) {
    if (s_hooksInstalled) return;
    s_hooksInstalled = YES;

    VdsSeedUserDefaults();

    static dispatch_once_t onceUD;
    dispatch_once(&onceUD, ^{
        Method m = class_getInstanceMethod([NSUserDefaults class], @selector(boolForKey:));
        if (m) {
            orig_boolForKey = (BOOL(*)(id,SEL,NSString*))method_getImplementation(m);
            method_setImplementation(m, (IMP)VdsHook_boolForKey);
        }
    });

    // StoreModel
    Class sm = objc_getClass("StoreModel");
    if (sm) {
        NSArray *boolSels = @[
            @"activeSubscription", @"subscriptionActive", @"proFeaturesUnlocked",
            @"autoRenewON", @"ownsAutoStopPack", @"isBlackPassEnabled",
            @"testActiveSubscription", @"hadSubscriptionOnce",
        ];
        for (NSString *s in boolSels)
            VdsSwizzle(sm, NSSelectorFromString(s), (IMP)Vds_YES, "B@:");
        NSArray *boolArgSels = @[
            @"boughtProduct:", @"ownsProduct:", @"hasOwnedSubscription:",
            @"isSubscriptionProduct:", @"isPaidProduct:", @"canBuyProduct:",
        ];
        for (NSString *s in boolArgSels)
            VdsSwizzle(sm, NSSelectorFromString(s), (IMP)Vds_YES1, "B@:@");
        VdsSwizzle(sm, @selector(buyProduct:inPlace:), (IMP)Vds_YES2, "B@:@B");
        VdsSwizzle(sm, @selector(numberOfTheseProductsOwned:), (IMP)Vds_CountOwned, "q@:@");
        VdsSwizzle(sm, @selector(numberOfPacksOwned), (IMP)Vds_90, "q@:");
        VdsSwizzle(sm, @selector(purchasedCount), (IMP)Vds_90, "q@:");
        VdsSwizzle(sm, NSSelectorFromString(@"allAccessPassString"), (IMP)Vds_Str2, "@@:");
        VdsSwizzle(sm, NSSelectorFromString(@"subscriptionExpirationDateIA5String"), (IMP)Vds_Str1, "@@:");
        VdsSwizzle(sm, NSSelectorFromString(@"subscriptionIDWithLatestExpirationDate"), (IMP)Vds_Str2, "@@:");
        VdsSwizzle(sm, NSSelectorFromString(@"subscriptionGroupToShow"), (IMP)Vds_Str3, "@@:");
        VdsSwizzle(sm, @selector(expirationDateForSubscriptionID:), (IMP)Vds_FarFuture, "@@:@");
        VdsSwizzle(sm, @selector(ownedProducts), (IMP)Vds_Owned, "@@:");
        VdsSwizzle(sm, @selector(ownedProductIDList), (IMP)Vds_OwnedIDs, "@@:");
        VdsSwizzle(sm, @selector(refundedProducts), (IMP)Vds_EmptyDict, "@@:");
        VdsSwizzle(sm, NSSelectorFromString(@"unownedPacks"), (IMP)Vds_Empty, "@@:");
        VdsSwizzle(sm, NSSelectorFromString(@"unpurchasedPacks"), (IMP)Vds_Empty, "@@:");
        VdsSwizzle(sm, NSSelectorFromString(@"isFreeTrial"), (IMP)Vds_NO, "B@:");
        VdsSwizzle(sm, NSSelectorFromString(@"freeTrial"), (IMP)Vds_NO, "B@:");
        VdsSwizzle(sm, NSSelectorFromString(@"yearPassOnSale"), (IMP)Vds_NO, "B@:");
        VdsSwizzle(sm, NSSelectorFromString(@"showUnlockableProductDialog:"), (IMP)Vds_Nil1, "@@:@");
    } else { VdsLogWarn(@"Không tìm thấy StoreModel"); }

    // VideoPreviewVC
    Class vp = objc_getClass("VideoPreviewVC");
    if (vp) {
        VdsSwizzle(vp, NSSelectorFromString(@"showDemoViewWithButtonImage:productID:animated:"),
                   (IMP)Vds_NilDemo, "@@:@@B");
        VdsSwizzle(vp, NSSelectorFromString(@"showDemoViewForStyle:animated:"), (IMP)Vds_Nil1, "@@:@B");
        VdsSwizzle(vp, NSSelectorFromString(@"showDemoView:"), (IMP)Vds_Nil1, "@@:@");
    }

    // QRCodeManager
    Class qr = objc_getClass("QRCodeManager");
    if (qr) {
        VdsSwizzle(qr, @selector(validQRCheck:), (IMP)Vds_QRC_Valid, "B@:@");
        VdsSwizzle(qr, @selector(validCode:), (IMP)Vds_QRC_Valid, "B@:@");
        VdsSwizzle(qr, @selector(setQRCodeUsed:), (IMP)Vds_QRC_SetUsed, "v@:B");
    }

    // SubscriptionGroupDeterminer + SubscriptionsVC (Swift)
    NSArray *sgdNames = @[
        @"_TtC10Video_Star27SubscriptionGroupDeterminer",
        @"_TtC10Video_Star26SubscriptionGroupDeterminer",
        @"_TtC9VideoStar27SubscriptionGroupDeterminer",
    ];
    for (NSString *n in sgdNames) {
        Class c = NSClassFromString(n); if (!c) continue;
        VdsSwizzle(c, NSSelectorFromString(@"determineSubscriptionGroupObjCWithCompletion:"),
                   (IMP)Vds_complete1, "v@:@?");
        VdsSwizzle(c, NSSelectorFromString(@"checkSubscriptionGroup"), (IMP)Vds_noop, "v@:");
        VdsSwizzle(c, NSSelectorFromString(@"prepareToCheckSubscriptionGroup"), (IMP)Vds_noop, "v@:");
        VdsLogOK(@"Hooked %@", n);
    }
    NSArray *subVCNames = @[
        @"_TtC10Video_Star15SubscriptionsVC",
        @"_TtC9VideoStar15SubscriptionsVC",
    ];
    for (NSString *n in subVCNames) {
        Class c = NSClassFromString(n); if (!c) continue;
        VdsSwizzle(c, NSSelectorFromString(@"isShowingSubscriptionErrorPopup"), (IMP)Vds_False, "B@:");
        VdsSwizzle(c, NSSelectorFromString(@"setIsShowingSubscriptionErrorPopup:"), (IMP)Vds_noopBool, "v@:B");
        VdsSwizzle(c, NSSelectorFromString(@"isRefreshingSubscription"), (IMP)Vds_False, "B@:");
        VdsLogOK(@"Hooked %@", n);
    }

    // Popup interceptor
    static dispatch_once_t onceP;
    dispatch_once(&onceP, ^{
        Method m = class_getInstanceMethod([UIViewController class],
                                           @selector(presentViewController:animated:completion:));
        if (m) {
            orig_present = (void(*)(id,SEL,UIViewController*,BOOL,void(^)(void)))method_getImplementation(m);
            method_setImplementation(m, (IMP)Vds_present);
        }
    });

    VdsLogOK(@"✅ Tổng hook: %d OK / %d fail", g_hookCountOK, g_hookCountFail);
}

// ============================================================
//  10. POPUP KÍCH HOẠT MONOCHROME SIÊU ĐẸP
// ============================================================
@interface VdsActivationVC : UIViewController
@end

@implementation VdsActivationVC {
    UIView *_card;
    UIButton *_enableButton;
    BOOL _processing;
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    [self buildUI];
}

- (void)buildUI {
    // --- Nền tối với gradient monochrome ---
    CAGradientLayer *bg = [CAGradientLayer layer];
    bg.colors = @[
        (id)[UIColor colorWithWhite:0.10 alpha:1.0].CGColor,
        (id)[UIColor colorWithWhite:0.02 alpha:1.0].CGColor,
        (id)[UIColor colorWithWhite:0.00 alpha:1.0].CGColor,
    ];
    bg.locations = @[@0.0, @0.6, @1.0];
    bg.startPoint = CGPointMake(0, 0);
    bg.endPoint = CGPointMake(1, 1);
    bg.frame = [UIScreen mainScreen].bounds;
    [self.view.layer addSublayer:bg];

    // Vignette (radial tối ở 4 góc)
    CAGradientLayer *vignette = [CAGradientLayer layer];
    vignette.type = kCAGradientLayerRadial;
    vignette.colors = @[
        (id)[UIColor colorWithWhite:0.0 alpha:0.0].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:0.0].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:0.55].CGColor,
    ];
    vignette.locations = @[@0.0, @0.55, @1.0];
    vignette.startPoint = CGPointMake(0.5, 0.45);
    vignette.endPoint = CGPointMake(1.0, 1.0);
    vignette.frame = [UIScreen mainScreen].bounds;
    [self.view.layer addSublayer:vignette];

    // --- Card ---
    _card = [UIView new];
    _card.translatesAutoresizingMaskIntoConstraints = NO;
    _card.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.96];
    _card.layer.cornerRadius = 30;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.layer.borderWidth = 1.0;
    _card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.10].CGColor;
    _card.layer.shadowColor = [UIColor blackColor].CGColor;
    _card.layer.shadowOpacity = 0.7;
    _card.layer.shadowRadius = 40;
    _card.layer.shadowOffset = CGSizeMake(0, 20);
    [self.view addSubview:_card];
    [NSLayoutConstraint activateConstraints:@[
        [_card.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [_card.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [_card.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.view.leadingAnchor constant:22],
        [_card.trailingAnchor constraintLessThanOrEqualToAnchor:self.view.trailingAnchor constant:-22],
        [_card.widthAnchor constraintLessThanOrEqualToConstant:390],
    ]];

    // --- Icon vòng tròn có glow ---
    UIView *iconCircle = [UIView new];
    iconCircle.translatesAutoresizingMaskIntoConstraints = NO;
    iconCircle.backgroundColor = [UIColor colorWithWhite:0.14 alpha:1.0];
    iconCircle.layer.cornerRadius = 44;
    iconCircle.layer.cornerCurve = kCACornerCurveContinuous;
    iconCircle.layer.borderWidth = 1.5;
    iconCircle.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.18].CGColor;
    // Glow trắng nhẹ
    iconCircle.layer.shadowColor = [UIColor whiteColor].CGColor;
    iconCircle.layer.shadowOpacity = 0.22;
    iconCircle.layer.shadowRadius = 22;
    iconCircle.layer.shadowOffset = CGSizeZero;
    [_card addSubview:iconCircle];

    UIImageView *icon = [UIImageView new];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.tintColor = [UIColor whiteColor];
    UIImage *sym = [UIImage systemImageNamed:@"crown.fill"];
    if (!sym) sym = [UIImage systemImageNamed:@"star.fill"];
    icon.image = sym;
    [iconCircle addSubview:icon];
    [NSLayoutConstraint activateConstraints:@[
        [iconCircle.topAnchor constraintEqualToAnchor:_card.topAnchor constant:36],
        [iconCircle.centerXAnchor constraintEqualToAnchor:_card.centerXAnchor],
        [iconCircle.widthAnchor constraintEqualToConstant:88],
        [iconCircle.heightAnchor constraintEqualToConstant:88],
        [icon.centerXAnchor constraintEqualToAnchor:iconCircle.centerXAnchor],
        [icon.centerYAnchor constraintEqualToAnchor:iconCircle.centerYAnchor],
        [icon.widthAnchor constraintEqualToConstant:40],
        [icon.heightAnchor constraintEqualToConstant:40],
    ]];

    // Pulse glow on icon
    CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    pulse.fromValue = @1.0; pulse.toValue = @1.04;
    pulse.duration = 1.6;
    pulse.autoreverses = YES;
    pulse.repeatCount = HUGE_VALF;
    pulse.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [iconCircle.layer addAnimation:pulse forKey:@"pulse"];

    // --- Tiêu đề ---
    UILabel *title = [UILabel new];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    NSMutableAttributedString *ts = [[NSMutableAttributedString alloc]
        initWithString:@"VIDEO STAR PRO"];
    [ts addAttributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:26 weight:UIFontWeightHeavy],
        NSForegroundColorAttributeName: [UIColor whiteColor],
        NSKernAttributeName: @(2.2),
    } range:NSMakeRange(0, ts.length)];
    title.attributedText = ts;
    title.textAlignment = NSTextAlignmentCenter;
    [_card addSubview:title];

    // --- Phụ đề ---
    UILabel *sub = [UILabel new];
    sub.translatesAutoresizingMaskIntoConstraints = NO;
    sub.text = @"Mở khóa toàn bộ tính năng cao cấp";
    sub.textColor = [UIColor colorWithWhite:0.62 alpha:1.0];
    sub.font = [UIFont systemFontOfSize:15 weight:UIFontWeightRegular];
    sub.textAlignment = NSTextAlignmentCenter;
    sub.numberOfLines = 0;
    [_card addSubview:sub];

    // --- Đường phân cách ---
    UIView *divider = [UIView new];
    divider.translatesAutoresizingMaskIntoConstraints = NO;
    divider.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
    [_card addSubview:divider];

    // --- Danh sách tính năng ---
    NSArray *features = @[
        @"90+ gói hiệu ứng Pro",
        @"All-Access Pass đã kích hoạt",
        @"Chống văng app khi sideload",
        @"Kích hoạt 1 lần duy nhất",
    ];
    UIStackView *stack = [UIStackView new];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 14;
    [_card addSubview:stack];
    for (NSString *f in features) [stack addArrangedSubview:[self makeFeatureRow:f]];

    // --- Nút bật ---
    _enableButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _enableButton.translatesAutoresizingMaskIntoConstraints = NO;
    _enableButton.backgroundColor = [UIColor colorWithWhite:0.98 alpha:1.0];
    [_enableButton setTitle:@"KÍCH HOẠT NGAY" forState:UIControlStateNormal];
    [_enableButton setTitleColor:[UIColor colorWithWhite:0.05 alpha:1.0] forState:UIControlStateNormal];
    _enableButton.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    _enableButton.layer.cornerRadius = 16;
    _enableButton.layer.cornerCurve = kCACornerCurveContinuous;
    [_enableButton addTarget:self action:@selector(enableTapped)
            forControlEvents:UIControlEventTouchUpInside];
    [_card addSubview:_enableButton];

    // --- Footer ---
    UILabel *footer = [UILabel new];
    footer.translatesAutoresizingMaskIntoConstraints = NO;
    footer.text = @"Thông báo này chỉ hiện 1 lần duy nhất";
    footer.textColor = [UIColor colorWithWhite:0.42 alpha:1.0];
    footer.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    footer.textAlignment = NSTextAlignmentCenter;
    [_card addSubview:footer];

    // --- Constraints ---
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:iconCircle.bottomAnchor constant:22],
        [title.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:24],
        [title.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-24],

        [sub.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:8],
        [sub.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [sub.trailingAnchor constraintEqualToAnchor:title.trailingAnchor],

        [divider.topAnchor constraintEqualToAnchor:sub.bottomAnchor constant:22],
        [divider.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:28],
        [divider.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-28],
        [divider.heightAnchor constraintEqualToConstant:1.0],

        [stack.topAnchor constraintEqualToAnchor:divider.bottomAnchor constant:22],
        [stack.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:32],
        [stack.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-32],

        [_enableButton.topAnchor constraintEqualToAnchor:stack.bottomAnchor constant:30],
        [_enableButton.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:24],
        [_enableButton.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-24],
        [_enableButton.heightAnchor constraintEqualToConstant:54],

        [footer.topAnchor constraintEqualToAnchor:_enableButton.bottomAnchor constant:14],
        [footer.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:24],
        [footer.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-24],
        [footer.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor constant:-24],
    ]];

    // --- Animation intro ---
    _card.transform = CGAffineTransformMakeScale(0.88, 0.88);
    _card.alpha = 0.0;
    [self.view layoutIfNeeded];
    [UIView animateWithDuration:0.55 delay:0
         usingSpringWithDamping:0.78 initialSpringVelocity:0.6
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        _card.transform = CGAffineTransformIdentity;
        _card.alpha = 1.0;
    } completion:nil];
}

- (UIView *)makeFeatureRow:(NSString *)text {
    UIView *row = [UIView new];
    row.translatesAutoresizingMaskIntoConstraints = NO;

    UIImageView *check = [UIImageView new];
    check.translatesAutoresizingMaskIntoConstraints = NO;
    check.image = [UIImage systemImageNamed:@"checkmark.circle.fill"];
    check.tintColor = [UIColor whiteColor];
    check.contentMode = UIViewContentModeScaleAspectFit;
    [row addSubview:check];

    UILabel *lbl = [UILabel new];
    lbl.translatesAutoresizingMaskIntoConstraints = NO;
    lbl.text = text;
    lbl.textColor = [UIColor colorWithWhite:0.86 alpha:1.0];
    lbl.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    lbl.numberOfLines = 0;
    [row addSubview:lbl];

    [NSLayoutConstraint activateConstraints:@[
        [check.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
        [check.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [check.widthAnchor constraintEqualToConstant:20],
        [check.heightAnchor constraintEqualToConstant:20],
        [lbl.leadingAnchor constraintEqualToAnchor:check.trailingAnchor constant:12],
        [lbl.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        [lbl.topAnchor constraintEqualToAnchor:row.topAnchor],
        [lbl.bottomAnchor constraintEqualToAnchor:row.bottomAnchor],
    ]];
    return row;
}

- (void)enableTapped {
    if (_processing) return;
    _processing = YES;

    // Haptic
    UIImpactFeedbackGenerator *h = [[UIImpactFeedbackGenerator alloc]
                                    initWithStyle:UIImpactFeedbackStyleMedium];
    [h impactOccurred];

    // Đổi nút
    [_enableButton setTitle:@"ĐANG KÍCH HOẠT..." forState:UIControlStateNormal];
    _enableButton.backgroundColor = [UIColor colorWithWhite:0.75 alpha:1.0];

    // Scale nhẹ
    [UIView animateWithDuration:0.12 animations:^{
        _card.transform = CGAffineTransformMakeScale(0.97, 0.97);
    } completion:^(BOOL finished) {
        // Cài hook + set cờ
        VdsSetActivated();
        VdsInstallAllUnlockHooks();

        // Đổi nút xong
        [_enableButton setTitle:@"ĐÃ KÍCH HOẠT ✓" forState:UIControlStateNormal];
        _enableButton.backgroundColor = [UIColor colorWithWhite:0.98 alpha:1.0];

        // Fade out toàn bộ
        [UIView animateWithDuration:0.55 delay:0.35
                            options:UIViewAnimationOptionCurveEaseInOut
                         animations:^{
            _card.transform = CGAffineTransformMakeScale(0.88, 0.88);
            _card.alpha = 0.0;
            self.view.alpha = 0.0;
        } completion:^(BOOL done) {
            [self dismissViewControllerAnimated:NO completion:^{
                VdsLogOK(@"🎉 Người dùng đã kích hoạt Pro!");
            }];
        }];
    }];
}
@end

// ============================================================
//  11. KIỂM TRA & HIỆN POPUP
// ============================================================
static void VdsCheckActivationAndPrompt(void) {
    if (!VdsIsVideoStarProcess()) return;

    if (VdsIsActivated()) {
        if (!s_hooksInstalled) VdsInstallAllUnlockHooks();
        return;
    }

    static BOOL s_prompted = NO;
    if (s_prompted) return;

    // Tìm VC đang hiển thị trên cùng
    UIWindow *keyWin = nil;
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        if (w.isKeyWindow && w.rootViewController) { keyWin = w; break; }
    }
    if (!keyWin) return;
    UIViewController *top = keyWin.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    if (top.view.window == nil) return;

    s_prompted = YES;

    VdsActivationVC *vc = [VdsActivationVC new];
    vc.modalPresentationStyle = UIModalPresentationOverFullScreen;
    vc.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    [top presentViewController:vc animated:YES completion:^{
        VdsLogOK(@"Đã hiện popup kích hoạt Pro.");
    }];
}

// ============================================================
//  12. VIEWDIDAPPEAR (đảm bảo popup chỉ hiện khi app đã có UI)
// ============================================================
static void (*orig_vda)(id, SEL, BOOL) = NULL;
static void Vds_viewDidAppear(UIViewController *self, SEL _cmd, BOOL animated) {
    if (orig_vda) orig_vda(self, _cmd, animated);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35*NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        VdsCheckActivationAndPrompt();
    });
}

// ============================================================
//  13. CONSTRUCTOR
// ============================================================
__attribute__((constructor))
static void UnlockProPainuzz_Init(void) {
    if (!VdsIsVideoStarProcess()) return;

    VdsLog(@"🚀 Khởi động UnlockProPainuzz (PID=%d, iOS=%@)",
           getpid(), [[UIDevice currentDevice] systemVersion]);

    // 1) CloudKit mock LUÔN chạy để chống văng
    VdsInstallCloudKitMock();

    // 2) Nếu đã kích hoạt → cài hook ngay
    if (VdsIsActivated()) {
        VdsLogOK(@"Đã kích hoạt trước đó → cài hook ngay.");
        VdsInstallAllUnlockHooks();
    } else {
        VdsLog(@"Chưa kích hoạt → sẽ hiện popup sau khi UI sẵn sàng.");
    }

    // 3) Hook viewDidAppear để kiểm tra/hiện popup
    static dispatch_once_t onceVDA;
    dispatch_once(&onceVDA, ^{
        Method m = class_getInstanceMethod([UIViewController class], @selector(viewDidAppear:));
        if (m) {
            orig_vda = (void(*)(id,SEL,BOOL))method_getImplementation(m);
            method_setImplementation(m, (IMP)Vds_viewDidAppear);
        }
    });

    // 4) Backup: lắng nghe app active (phòng khi viewDidAppear không bắt được)
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidBecomeActiveNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification * _Nonnull note) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6*NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            VdsCheckActivationAndPrompt();
        });
    }];
}
