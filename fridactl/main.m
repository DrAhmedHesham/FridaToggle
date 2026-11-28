// fridactl: minimal setuid-root helper for FridaToggle.
//
//   fridactl status   exit 0 if frida-server is loaded, 1 if not
//   fridactl on       enable at boot + start now
//   fridactl off      stop now + disable at boot
//
// It takes no other input: fixed paths, fixed label, empty environment,
// no shell. The only thing it can do is load/unload frida-server.

#import <Foundation/Foundation.h>
#include <fcntl.h>
#include <spawn.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

#define LAUNCHCTL "/var/jb/usr/bin/launchctl"
#define PLIST     "/var/jb/Library/LaunchDaemons/re.frida.server.plist"
#define LABEL     "re.frida.server"

static int Run(char *const argv[]) {
    posix_spawn_file_actions_t fa;
    posix_spawn_file_actions_init(&fa);
    posix_spawn_file_actions_addopen(&fa, STDOUT_FILENO, "/dev/null", O_WRONLY, 0);
    posix_spawn_file_actions_addopen(&fa, STDERR_FILENO, "/dev/null", O_WRONLY, 0);
    char *envp[] = { "PATH=/var/jb/usr/bin:/var/jb/bin:/usr/bin:/bin", NULL };
    pid_t pid;
    int rc = posix_spawn(&pid, argv[0], &fa, NULL, argv, envp);
    posix_spawn_file_actions_destroy(&fa);
    if (rc != 0) return -1;
    int status = 0;
    if (waitpid(pid, &status, 0) < 0) return -1;
    return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

static BOOL IsLoaded(void) {
    char *argv[] = { LAUNCHCTL, "list", LABEL, NULL };
    return Run(argv) == 0;
}

// Persist the boot state in the daemon plist itself ("Disabled" key),
// which is what the jailbreak's launch-daemon loader honours at boot.
static BOOL SetDisabled(BOOL disabled) {
    NSString *path = @PLIST;
    NSMutableDictionary *plist = [NSMutableDictionary dictionaryWithContentsOfFile:path];
    if (!plist) return NO;
    if (disabled) plist[@"Disabled"] = @YES;
    else [plist removeObjectForKey:@"Disabled"];
    if (![plist writeToFile:path atomically:YES]) return NO;
    chown(PLIST, 0, 0);
    chmod(PLIST, 0644);
    return YES;
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        if (argc != 2) {
            fprintf(stderr, "usage: fridactl on|off|status\n");
            return 64;
        }
        if (setgid(0) != 0 || setuid(0) != 0) {
            fprintf(stderr, "fridactl: must be installed setuid root\n");
            return 77;
        }
        umask(022);

        if (access(PLIST, F_OK) != 0) {
            fprintf(stderr, "fridactl: frida-server is not installed\n");
            return 69;
        }

        const char *cmd = argv[1];
        if (strcmp(cmd, "status") == 0) {
            BOOL on = IsLoaded();
            puts(on ? "on" : "off");
            return on ? 0 : 1;
        }
        if (strcmp(cmd, "on") == 0) {
            SetDisabled(NO);
            if (!IsLoaded()) {
                char *a[] = { LAUNCHCTL, "load", "-w", PLIST, NULL };
                Run(a);
            }
            BOOL on = IsLoaded();
            puts(on ? "on" : "failed");
            return on ? 0 : 1;
        }
        if (strcmp(cmd, "off") == 0) {
            if (IsLoaded()) {
                char *a[] = { LAUNCHCTL, "unload", "-w", PLIST, NULL };
                Run(a);
            }
            SetDisabled(YES);
            BOOL on = IsLoaded();
            puts(on ? "failed" : "off");
            return on ? 1 : 0;
        }
        fprintf(stderr, "usage: fridactl on|off|status\n");
        return 64;
    }
}
