// FridaToggle: Control Center module that starts/stops frida-server.
// All privileged work is done by the fridactl helper (on | off | status).

#import <UIKit/UIKit.h>
#import <ControlCenterUIKit/CCUIToggleModule.h>
#include <fcntl.h>
#include <spawn.h>
#include <sys/wait.h>

#define FRIDACTL "/var/jb/usr/libexec/fridactl"

static int RunFridactl(const char *arg) {
    posix_spawn_file_actions_t fa;
    posix_spawn_file_actions_init(&fa);
    posix_spawn_file_actions_addopen(&fa, STDOUT_FILENO, "/dev/null", O_WRONLY, 0);
    posix_spawn_file_actions_addopen(&fa, STDERR_FILENO, "/dev/null", O_WRONLY, 0);

    char *argv[] = { (char *)FRIDACTL, (char *)arg, NULL };
    char *envp[] = { NULL };
    pid_t pid;
    int rc = posix_spawn(&pid, FRIDACTL, &fa, NULL, argv, envp);
    posix_spawn_file_actions_destroy(&fa);
    if (rc != 0) return -1;

    int status = 0;
    if (waitpid(pid, &status, 0) < 0) return -1;
    return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

#pragma mark - Toast banner

static UIWindow *gToastWindow;
static NSUInteger gToastGeneration;

static UIWindowScene *ActiveWindowScene(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class] &&
            scene.activationState == UISceneActivationStateForegroundActive) {
            return (UIWindowScene *)scene;
        }
    }
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class]) return (UIWindowScene *)scene;
    }
    return nil;
}

// Small pill at the top of the screen, shown above Control Center.
static void ShowToast(UIWindow *host, NSString *text, NSString *symbol, UIColor *tint) {
    NSUInteger generation = ++gToastGeneration;
    gToastWindow.hidden = YES;
    gToastWindow = nil;

    UIWindowScene *scene = host.windowScene ?: ActiveWindowScene();
    UIWindow *window = scene ? [[UIWindow alloc] initWithWindowScene:scene]
                             : [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    window.frame = host ? host.bounds : UIScreen.mainScreen.bounds;
    window.windowLevel = MAX(host ? host.windowLevel : 0, UIWindowLevelAlert) + 50;
    window.backgroundColor = UIColor.clearColor;
    window.userInteractionEnabled = NO;
    window.rootViewController = [UIViewController new];
    window.rootViewController.view.backgroundColor = UIColor.clearColor;

    UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark];
    UIVisualEffectView *pill = [[UIVisualEffectView alloc] initWithEffect:blur];
    pill.layer.cornerRadius = 22;
    pill.layer.cornerCurve = kCACornerCurveContinuous;
    pill.clipsToBounds = YES;

    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:cfg]];
    icon.tintColor = tint;
    icon.contentMode = UIViewContentModeScaleAspectFit;

    UILabel *label = [UILabel new];
    label.text = text;
    label.textColor = UIColor.whiteColor;
    label.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[ icon, label ]];
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.spacing = 8;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [pill.contentView addSubview:stack];

    UIView *root = window.rootViewController.view;
    pill.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:pill];

    CGFloat top = (host ? host.safeAreaInsets.top : 0) + 6;
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:pill.contentView.leadingAnchor constant:18],
        [stack.trailingAnchor constraintEqualToAnchor:pill.contentView.trailingAnchor constant:-18],
        [stack.centerYAnchor constraintEqualToAnchor:pill.contentView.centerYAnchor],
        [pill.heightAnchor constraintEqualToConstant:44],
        [pill.centerXAnchor constraintEqualToAnchor:root.centerXAnchor],
        [pill.topAnchor constraintEqualToAnchor:root.topAnchor constant:top],
    ]];

    gToastWindow = window;
    window.hidden = NO;

    pill.alpha = 0;
    pill.transform = CGAffineTransformMakeTranslation(0, -16);
    [UIView animateWithDuration:0.25 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0
                        options:0 animations:^{
        pill.alpha = 1;
        pill.transform = CGAffineTransformIdentity;
    } completion:nil];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (generation != gToastGeneration) return;  // a newer toast replaced this one
        [UIView animateWithDuration:0.25 animations:^{
            pill.alpha = 0;
            pill.transform = CGAffineTransformMakeTranslation(0, -16);
        } completion:^(BOOL finished) {
            if (generation != gToastGeneration) return;
            gToastWindow.hidden = YES;
            gToastWindow = nil;
        }];
    });
}

#pragma mark - Module

@interface FridaToggle : CCUIToggleModule
@end

@implementation FridaToggle {
    BOOL _on;
    BOOL _busy;
    CFAbsoluteTime _lastCheck;
}

- (instancetype)init {
    if ((self = [super init])) {
        _on = (RunFridactl("status") == 0);
        _lastCheck = CFAbsoluteTimeGetCurrent();
    }
    return self;
}

- (UIImage *)iconGlyph {
    UIImageSymbolConfiguration *cfg =
        [UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightSemibold];
    return [UIImage systemImageNamed:@"ladybug.fill" withConfiguration:cfg];
}

- (UIColor *)selectedColor {
    return [UIColor systemOrangeColor];
}

// Re-check the real state (at most every 2 s) so the toggle stays correct
// if frida-server was started/stopped from the command line.
- (BOOL)isSelected {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (!_busy && now - _lastCheck > 2.0) {
        _lastCheck = now;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            BOOL running = (RunFridactl("status") == 0);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!self->_busy && running != self->_on) {
                    self->_on = running;
                    [self refreshState];
                }
            });
        });
    }
    return _on;
}

- (void)setSelected:(BOOL)selected {
    if (_busy) return;
    _busy = YES;
    _on = selected;
    [self refreshState];

    UIWindow *host = self.contentViewController.viewIfLoaded.window;

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        RunFridactl(selected ? "on" : "off");
        BOOL running = (RunFridactl("status") == 0);
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_on = running;
            self->_busy = NO;
            self->_lastCheck = CFAbsoluteTimeGetCurrent();
            [self refreshState];

            if (running == selected) {
                ShowToast(host,
                          running ? @"Frida Server On" : @"Frida Server Off",
                          running ? @"ladybug.fill" : @"ladybug",
                          running ? UIColor.systemOrangeColor : UIColor.systemGrayColor);
            } else {
                ShowToast(host,
                          selected ? @"Frida Server failed to start" : @"Frida Server failed to stop",
                          @"exclamationmark.triangle.fill",
                          UIColor.systemRedColor);
            }
        });
    });
}

@end
