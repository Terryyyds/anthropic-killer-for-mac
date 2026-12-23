// launchd owns the socket. No setuid executable and no persistent listener.
#include <launch.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <poll.h>
#include <unistd.h>
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <signal.h>
#include <errno.h>
#include <time.h>

#define DIR "/var/db/local.claude.menu/"
#define ENDPOINT "/var/run/local.claude.update.sock"

static int ready(int fd, int ms) {
    struct pollfd p = {.fd=fd, .events=POLLIN};
    int n;
    do n=poll(&p,1,ms); while(n<0 && errno==EINTR);
    return n>0 && (p.revents & POLLIN);
}

static int request(const char *op) {
    char code = !strcmp(op,"software") ? 'S' : !strcmp(op,"networks") ? 'N' : 0;
    if (!code) return 2;
    struct sockaddr_un addr = {.sun_len=sizeof(addr), .sun_family=AF_UNIX, .sun_path=ENDPOINT};
    int fd=socket(AF_UNIX,SOCK_STREAM,0);
    if (fd<0 || connect(fd,(struct sockaddr *)&addr,sizeof(addr))) return 3;
    unsigned char result;
    if (write(fd,&code,1)!=1 || !ready(fd,420000) || read(fd,&result,1)!=1) return 3;
    return result;
}

static int runUpdate(const char *op) {
    pid_t pid=fork();
    if (pid<0) return 1;
    if (!pid) {
        execl(DIR "update","update",op,(char *)NULL);
        _exit(1);
    }
    int status;
    while(waitpid(pid,&status,0)<0) if(errno!=EINTR) return 1;
    if (!WIFEXITED(status)) return 3;
    return WEXITSTATUS(status)==4 ? 4 : WEXITSTATUS(status)==0 ? 0 : 1;
}

static int handle(int fd) {
    struct stat console, recent;
    uid_t uid;
    gid_t gid;
    char code;
    if (getpeereid(fd,&uid,&gid) || stat("/dev/console",&console) || !uid ||
        uid!=console.st_uid || !ready(fd,1500) || read(fd,&code,1)!=1) return 2;
    // Only fixed task names can reach the root-owned updater.
    if (code!='S' && code!='N') return 2;
    const char *stamp=code=='S' ? DIR "software.code" : DIR "networks.code";
    double age;
    if (!stat(stamp,&recent) && (age=difftime(time(NULL),recent.st_mtime))>=0 && age<10) {
        int cached=open(stamp,O_RDONLY);
        char rc;
        if (cached>=0) {
            ssize_t n=read(cached,&rc,1);
            close(cached);
            if (n==1) return rc=='0' ? 0 : 1;
        }
    }
    return runUpdate(code=='S' ? "software" : "networks");
}

int main(int argc, char **argv) {
    signal(SIGPIPE,SIG_IGN);
    if (argc==2) return request(argv[1]);
    if (argc!=1 || geteuid()!=0) return 2;
    int *fds=NULL;
    size_t count=0;
    if (launch_activate_socket("Checks",&fds,&count) || count!=1) return 3;
    int listener=fds[0];
    free(fds);
    if (fcntl(listener,F_SETFD,FD_CLOEXEC)<0) return 3;
    // A timer or boot launch has no queued client.
    if (!ready(listener,0)) runUpdate("scheduled");
    for (int i=0;i<12 && ready(listener,350);++i) {
        int fd=accept(listener,NULL,NULL);
        if (fd<0) break;
        if (fcntl(fd,F_SETFD,FD_CLOEXEC)<0) {close(fd);continue;}
        unsigned char result=handle(fd);
        (void)write(fd,&result,1);
        close(fd);
    }
    return 0;
}
