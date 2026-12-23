// On-demand launchd service. No command strings or paths come from the client.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <launch.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/stat.h>
#include <poll.h>
#include <libproc.h>
#include <fcntl.h>
#include <unistd.h>
#include <signal.h>

#define ROOT "/var/db/local.claude.menu/"
#define MENU "/Applications/Anthropic Killer for Mac.app/Contents/MacOS/Killer"

static BOOL authorized(int fd, uid_t *uid) {
    struct stat console;
    gid_t gid;
    audit_token_t token;
    socklen_t len = sizeof(token);
    if (getpeereid(fd, uid, &gid) || !*uid || stat("/dev/console", &console) ||
        *uid != console.st_uid ||
        getsockopt(fd, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &len) || len != sizeof(token)) return NO;
    pid_t pid;
    len = sizeof(pid);
    char path[PROC_PIDPATHINFO_MAXSIZE];
    if (getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &pid, &len) ||
        proc_pidpath(pid, path, sizeof(path)) <= 0 || strcmp(path, MENU)) return NO;
    NSDictionary *attributes = @{(__bridge NSString *)kSecGuestAttributeAudit:
        [NSData dataWithBytes:&token length:sizeof(token)]};
    SecCodeRef guest = NULL;
    if (SecCodeCopyGuestWithAttributes(NULL, (__bridge CFDictionaryRef)attributes,
                                       kSecCSDefaultFlags, &guest)) return NO;
    NSString *policy = [NSString stringWithContentsOfFile:@ROOT "menu.requirement"
                                                encoding:NSUTF8StringEncoding error:nil];
    SecRequirementRef requirement = NULL;
    BOOL valid = policy && !SecRequirementCreateWithString((__bridge CFStringRef)policy, 0, &requirement)
        && !SecCodeCheckValidity(guest, kSecCSDefaultFlags, requirement);
    if (requirement) CFRelease(requirement);
    CFRelease(guest);
    return valid;
}

static BOOL readable(int fd, int timeout) {
    struct pollfd p = {.fd=fd, .events=POLLIN};
    return poll(&p,1,timeout)>0 && (p.revents & POLLIN);
}

static uint8_t handle(int fd) {
    uid_t uid;
    uint8_t code;
    if (!readable(fd,1500) || read(fd,&code,1)!=1 || !authorized(fd,&uid)) return 2;
    NSArray *actions = @[@"pause",@"pause30",@"pause60",@"resume",@"restart",
                         @"quit",@"manualstart",@"test",@"autoon",@"autooff"];
    if (code >= actions.count) return 2;
    NSString *op = actions[code];
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:@ROOT "monitor"];
    task.arguments = code >= 8 ? @[op, @(uid).stringValue] : @[op];
    task.environment = @{@"PATH":@"/usr/bin:/bin:/usr/sbin:/sbin", @"LC_ALL":@"C"};
    if (![task launchAndReturnError:nil]) return 1;
    [task waitUntilExit];
    return task.terminationStatus == 0 ? 0 : 1;
}

int main(void) {
    signal(SIGPIPE,SIG_IGN);
    int *fds = NULL;
    size_t count = 0;
    if (geteuid() || launch_activate_socket("Control",&fds,&count) || count!=1) return 3;
    int server = fds[0];
    free(fds);
    if (fcntl(server,F_SETFD,FD_CLOEXEC)<0) return 3;
    for (int i=0;i<24 && readable(server,1500);i++) @autoreleasepool {
        int fd=accept(server,NULL,NULL);
        if (fd<0) break;
        if (fcntl(fd,F_SETFD,FD_CLOEXEC)==0) {
            uint8_t rc=handle(fd);
            (void)write(fd,&rc,1);
        }
        close(fd);
    }
    return 0;
}
