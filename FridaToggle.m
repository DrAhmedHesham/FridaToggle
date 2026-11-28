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
        __weak FridaToggle *weakSelf = self;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            BOOL running = (RunFridactl("status") == 0);
            dispatch_async(dispatch_get_main_queue(), ^{
                FridaToggle *strongSelf = weakSelf;
                if (!strongSelf || strongSelf->_busy || running == strongSelf->_on) return;
                strongSelf->_on = running;
                [strongSelf refreshState];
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

    __weak FridaToggle *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        RunFridactl(selected ? "on" : "off");
        BOOL running = (RunFridactl("status") == 0);
        dispatch_async(dispatch_get_main_queue(), ^{
            FridaToggle *strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf->_on = running;
            strongSelf->_busy = NO;
            strongSelf->_lastCheck = CFAbsoluteTimeGetCurrent();
            [strongSelf refreshState];
        });
    });
}

@end
