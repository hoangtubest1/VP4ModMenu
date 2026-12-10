#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <mach-o/dyld.h>
#import <stdint.h>
#import <stdbool.h>
#import <string.h>

// ============================================================================
// Virtual Pool 4 iOS (v4.33, Bundle: com.celeris.VirtualPool4iPhone)
// Verified RVAs from decrypted ARM64 Mach-O (base 0x100000000):
//   - g_iapOwned[12]     : 0x12940c0 (int32_t[12])
//   - g_trackingEnabled  : 0x12941d8 (uint8_t)
//   - g_adsDisabled      : 0x1260f64 (int32_t)
//   - g_playerSettings   : 0x12924b0 (int32_t* -> [0..0x31] local, [+0xc8] override)
//   - g_pocketParams     : 0x11ee1e0 (double[...]: +0x00 side, +0x20 corner, +0xc0 throat)
//   - g_pocketExtraWidth : 0x11ee514 (float)
// ============================================================================

static constexpr uintptr_t kRvaIapOwned         = 0x12940c0;
static constexpr uintptr_t kRvaTrackingEnabled  = 0x12941d8;
static constexpr uintptr_t kRvaAdsDisabled      = 0x1260f64;
static constexpr uintptr_t kRvaPlayerSettings   = 0x12924b0;
static constexpr uintptr_t kRvaPocketParams     = 0x11ee1e0;
static constexpr uintptr_t kRvaPocketExtraWidth = 0x11ee514;

static intptr_t g_slide = 0;

// Feature toggles (persisted in NSUserDefaults)
static BOOL g_optUnlockPacks   = YES;
static BOOL g_optUnlimitedCash = YES;
static BOOL g_optOnlineAim     = YES;
static BOOL g_optBlockAds      = YES;
static BOOL g_optHugePockets   = NO;
static BOOL g_optDefaultOnline = YES;

// Snapshot for restoring pocket parameters when Huge Pockets is toggled off
static BOOL   g_pocketSaved   = NO;
static double g_origSideMouth = 0.0;
static double g_origCornMouth = 0.0;
static double g_origThroat    = 0.0;
static float  g_origExtraW    = 0.0f;
static BOOL   g_pocketApplied = NO;

static inline uintptr_t ResolveVA(uintptr_t rva) {
    return (uintptr_t)g_slide + 0x100000000ULL + rva;
}

static void LoadPrefs(void) {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud objectForKey:@"vp4_opt_packs"])   g_optUnlockPacks   = [ud boolForKey:@"vp4_opt_packs"];
    if ([ud objectForKey:@"vp4_opt_cash"])    g_optUnlimitedCash = [ud boolForKey:@"vp4_opt_cash"];
    if ([ud objectForKey:@"vp4_opt_aim"])     g_optOnlineAim     = [ud boolForKey:@"vp4_opt_aim"];
    if ([ud objectForKey:@"vp4_opt_ads"])     g_optBlockAds      = [ud boolForKey:@"vp4_opt_ads"];
    if ([ud objectForKey:@"vp4_opt_pockets"]) g_optHugePockets   = [ud boolForKey:@"vp4_opt_pockets"];
    if ([ud objectForKey:@"vp4_opt_default"]) g_optDefaultOnline = [ud boolForKey:@"vp4_opt_default"];
}

static void SavePrefs(void) {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setBool:g_optUnlockPacks   forKey:@"vp4_opt_packs"];
    [ud setBool:g_optUnlimitedCash forKey:@"vp4_opt_cash"];
    [ud setBool:g_optOnlineAim     forKey:@"vp4_opt_aim"];
    [ud setBool:g_optBlockAds      forKey:@"vp4_opt_ads"];
    [ud setBool:g_optHugePockets   forKey:@"vp4_opt_pockets"];
    [ud setBool:g_optDefaultOnline forKey:@"vp4_opt_default"];
    [ud synchronize];
}

// ============================================================================
// Runtime __DATA Sync (Zero __TEXT patching -> TrollFools compatible)
// ============================================================================

static void ApplyMemoryState(void) {
    if (g_slide == 0) {
        g_slide = _dyld_get_image_vmaddr_slide(0);
    }

    if (g_optUnlockPacks) {
        int32_t *iap = (int32_t *)ResolveVA(kRvaIapOwned);
        for (int i = 0; i < 12; i++) {
            iap[i] = 1;
        }
    }

    if (g_optOnlineAim) {
        uint8_t *tracking = (uint8_t *)ResolveVA(kRvaTrackingEnabled);
        *tracking = 1;
    }

    if (g_optBlockAds) {
        int32_t *adsDisabled = (int32_t *)ResolveVA(kRvaAdsDisabled);
        *adsDisabled = 1;
    }

    if (g_optDefaultOnline) {
        int32_t **ppSettings = (int32_t **)ResolveVA(kRvaPlayerSettings);
        int32_t *settings = *ppSettings;
        if (settings != NULL) {
            // Sync local user settings [0..0x31] into override block [+0xc8 bytes = +50 ints]
            memcpy((uint8_t *)settings + 0xc8, settings, 0xc8);
        }
    }

    // Pocket geometry live toggle (Offline only; restore when off)
    uint8_t *pocketBase = (uint8_t *)ResolveVA(kRvaPocketParams);
    double *sideMouth   = (double *)(pocketBase + 0x00);
    double *cornMouth   = (double *)(pocketBase + 0x20);
    double *throat      = (double *)(pocketBase + 0xc0);
    float  *extraW      = (float  *)ResolveVA(kRvaPocketExtraWidth);

    if (*sideMouth > 0.1 && !g_pocketSaved) {
        g_origSideMouth = *sideMouth;
        g_origCornMouth = *cornMouth;
        g_origThroat    = *throat;
        g_origExtraW    = *extraW;
        g_pocketSaved   = YES;
    }

    if (g_pocketSaved) {
        if (g_optHugePockets && !g_pocketApplied) {
            *sideMouth = g_origSideMouth + 2.0;
            *cornMouth = g_origCornMouth + 2.0;
            *throat    = g_origThroat    + 2.0;
            *extraW    = 2.0f;
            g_pocketApplied = YES;
        } else if (!g_optHugePockets && g_pocketApplied) {
            *sideMouth = g_origSideMouth;
            *cornMouth = g_origCornMouth;
            *throat    = g_origThroat;
            *extraW    = g_origExtraW;
            g_pocketApplied = NO;
        }
    }
}

// ============================================================================
// Pure ObjC Runtime Swizzles (No Substrate / ElleKit required)
// ============================================================================

static IMP g_origOwnsUnlockPack   = NULL;
static IMP g_origGetMoney         = NULL;
static IMP g_origUseMoney         = NULL;
static IMP g_origGetCredits       = NULL;
static IMP g_origUseCredit        = NULL;
static IMP g_origLoadAdMobAd      = NULL;
static IMP g_origIsRewardAdLoaded = NULL;

static BOOL hook_ownsUnlockPack(id self, SEL _cmd, NSInteger pack) {
    if (g_optUnlockPacks) return YES;
    return ((BOOL (*)(id, SEL, NSInteger))g_origOwnsUnlockPack)(self, _cmd, pack);
}

static NSInteger hook_getMoney(id self, SEL _cmd) {
    if (g_optUnlimitedCash) return 123592960;
    return ((NSInteger (*)(id, SEL))g_origGetMoney)(self, _cmd);
}

static void hook_useMoney(id self, SEL _cmd, NSInteger amount) {
    if (g_optUnlimitedCash) return;
    ((void (*)(id, SEL, NSInteger))g_origUseMoney)(self, _cmd, amount);
}

static NSInteger hook_getCredits(id self, SEL _cmd) {
    if (g_optUnlimitedCash) return 999;
    return ((NSInteger (*)(id, SEL))g_origGetCredits)(self, _cmd);
}

static void hook_useCredit(id self, SEL _cmd) {
    if (g_optUnlimitedCash) return;
    ((void (*)(id, SEL))g_origUseCredit)(self, _cmd);
}

static void hook_loadAdMobAd(id self, SEL _cmd) {
    if (g_optBlockAds) return;
    ((void (*)(id, SEL))g_origLoadAdMobAd)(self, _cmd);
}

static BOOL hook_isRewardAdLoaded(id self, SEL _cmd) {
    if (g_optBlockAds) return YES;
    return ((BOOL (*)(id, SEL))g_origIsRewardAdLoaded)(self, _cmd);
}

static void SwizzleMethod(Class cls, SEL sel, IMP replacement, IMP *origOut) {
    Method m = class_getInstanceMethod(cls, sel);
    if (m) {
        *origOut = method_setImplementation(m, replacement);
    }
}

static void InstallObjCHooks(void) {
    Class gvc = objc_getClass("GameViewController");
    if (!gvc) return;

    SwizzleMethod(gvc, @selector(ownsUnlockPack:),   (IMP)hook_ownsUnlockPack,   &g_origOwnsUnlockPack);
    SwizzleMethod(gvc, @selector(getMoney),          (IMP)hook_getMoney,         &g_origGetMoney);
    SwizzleMethod(gvc, @selector(useMoney:),         (IMP)hook_useMoney,         &g_origUseMoney);
    SwizzleMethod(gvc, @selector(getCredits),        (IMP)hook_getCredits,       &g_origGetCredits);
    SwizzleMethod(gvc, @selector(useCredit),         (IMP)hook_useCredit,        &g_origUseCredit);
    SwizzleMethod(gvc, @selector(loadAdMobAd),       (IMP)hook_loadAdMobAd,      &g_origLoadAdMobAd);
    SwizzleMethod(gvc, @selector(isRewardAdLoaded),  (IMP)hook_isRewardAdLoaded, &g_origIsRewardAdLoaded);
}

// ============================================================================
// Floating Mod Menu UI (UIWindow overlay)
// ============================================================================

@interface VP4MenuController : NSObject
@property (nonatomic, strong) UIWindow *overlayWindow;
@property (nonatomic, strong) UIButton *toggleButton;
@property (nonatomic, strong) UIView   *panelView;
@property (nonatomic, strong) NSTimer  *syncTimer;
+ (instancetype)shared;
- (void)installUI;
@end

@implementation VP4MenuController

+ (instancetype)shared {
    static VP4MenuController *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[VP4MenuController alloc] init];
    });
    return inst;
}

- (void)installUI {
    if (self.toggleButton) return;

    UIWindow *rootWin = nil;
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *ws = (UIWindowScene *)scene;
                for (UIWindow *w in ws.windows) {
                    if (w.isKeyWindow) { rootWin = w; break; }
                }
                if (!rootWin && ws.windows.count > 0) rootWin = ws.windows.firstObject;
            }
            if (rootWin) break;
        }
    }
    if (!rootWin) rootWin = [UIApplication sharedApplication].keyWindow;
    if (!rootWin) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self installUI];
        });
        return;
    }

    // Floating draggable button
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.frame = CGRectMake(20, 80, 56, 32);
    btn.backgroundColor = [UIColor colorWithRed:0.08 green:0.55 blue:0.32 alpha:0.90];
    btn.layer.cornerRadius = 16;
    btn.layer.borderWidth = 1.5;
    btn.layer.borderColor = [UIColor whiteColor].CGColor;
    [btn setTitle:@"VP4" forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [btn addTarget:self action:@selector(onTogglePanel) forControlEvents:UIControlEventTouchUpInside];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onPanButton:)];
    [btn addGestureRecognizer:pan];
    [rootWin addSubview:btn];
    self.toggleButton = btn;

    // Menu Panel
    CGFloat w = 270, h = 300;
    CGRect bounds = rootWin.bounds;
    UIView *panel = [[UIView alloc] initWithFrame:CGRectMake((bounds.size.width - w) * 0.5, (bounds.size.height - h) * 0.5, w, h)];
    panel.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.93];
    panel.layer.cornerRadius = 14;
    panel.layer.borderWidth = 1.0;
    panel.layer.borderColor = [UIColor colorWithWhite:0.35 alpha:1.0].CGColor;
    panel.hidden = YES;

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(14, 10, w - 50, 24)];
    title.text = @"VP4 Mod Menu (v4.33)";
    title.textColor = [UIColor whiteColor];
    title.font = [UIFont boldSystemFontOfSize:15];
    [panel addSubview:title];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    closeBtn.frame = CGRectMake(w - 38, 8, 28, 28);
    [closeBtn setTitle:@"✕" forState:UIControlStateNormal];
    [closeBtn setTitleColor:[UIColor lightGrayColor] forState:UIControlStateNormal];
    [closeBtn addTarget:self action:@selector(onTogglePanel) forControlEvents:UIControlEventTouchUpInside];
    [panel addSubview:closeBtn];

    NSArray *items = @[
        @{@"title": @"Unlock All Packs (IAP)",  @"tag": @1, @"val": @(g_optUnlockPacks)},
        @{@"title": @"Unlimited Cash & Credits",@"tag": @2, @"val": @(g_optUnlimitedCash)},
        @{@"title": @"Online Aim / Tracking",   @"tag": @3, @"val": @(g_optOnlineAim)},
        @{@"title": @"Block Ads + Free Reward", @"tag": @4, @"val": @(g_optBlockAds)},
        @{@"title": @"Default Online Settings", @"tag": @5, @"val": @(g_optDefaultOnline)},
        @{@"title": @"Offline Huge Pockets",    @"tag": @6, @"val": @(g_optHugePockets)},
    ];

    CGFloat y = 44;
    for (NSDictionary *item in items) {
        UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(14, y, w - 80, 32)];
        lbl.text = item[@"title"];
        lbl.textColor = [UIColor colorWithWhite:0.92 alpha:1.0];
        lbl.font = [UIFont systemFontOfSize:13];
        [panel addSubview:lbl];

        UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(w - 64, y, 51, 31)];
        sw.transform = CGAffineTransformMakeScale(0.82, 0.82);
        sw.on = [item[@"val"] boolValue];
        sw.tag = [item[@"tag"] integerValue];
        [sw addTarget:self action:@selector(onSwitchChanged:) forControlEvents:UIControlEventValueChanged];
        [panel addSubview:sw];
        y += 40;
    }

    [rootWin addSubview:panel];
    self.panelView = panel;

    self.syncTimer = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer * _Nonnull timer) {
        ApplyMemoryState();
    }];
}

- (void)onTogglePanel {
    self.panelView.hidden = !self.panelView.hidden;
    if (!self.panelView.hidden && self.toggleButton.superview) {
        [self.toggleButton.superview bringSubviewToFront:self.panelView];
        [self.toggleButton.superview bringSubviewToFront:self.toggleButton];
    }
}

- (void)onPanButton:(UIPanGestureRecognizer *)pan {
    UIView *v = pan.view;
    CGPoint tr = [pan translationInView:v.superview];
    v.center = CGPointMake(v.center.x + tr.x, v.center.y + tr.y);
    [pan setTranslation:CGPointZero inView:v.superview];
}

- (void)onSwitchChanged:(UISwitch *)sw {
    switch (sw.tag) {
        case 1: g_optUnlockPacks   = sw.on; break;
        case 2: g_optUnlimitedCash = sw.on; break;
        case 3: g_optOnlineAim     = sw.on; break;
        case 4: g_optBlockAds      = sw.on; break;
        case 5: g_optDefaultOnline = sw.on; break;
        case 6: g_optHugePockets   = sw.on; break;
        default: break;
    }
    SavePrefs();
    ApplyMemoryState();
}

@end

// ============================================================================
// Entry point
// ============================================================================

__attribute__((constructor))
static void VP4ModMenuInit(void) {
    LoadPrefs();
    InstallObjCHooks();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        ApplyMemoryState();
        [[VP4MenuController shared] installUI];
    });
}
