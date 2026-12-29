// init.c — /init of the Linux desktop guest (scripts/bench-desktop-vs-linux.sh):
// the least a Wayland desktop needs, in the order a distribution's boot does
// it. Mounts, the display driver (bochs, QEMU's -vga std), udev (weston finds
// the card and libinput the keyboard through it), seatd (weston's seat), then
// weston with desktop-shell, which starts keylat ([autolaunch] in weston.ini).
// Static, so it needs nothing from the image to start.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <unistd.h>

static void say(const char *s) {
    int fd = open("/dev/ttyS0", O_WRONLY | O_NOCTTY);
    if (fd >= 0) { (void)!write(fd, s, strlen(s)); close(fd); }
}

static pid_t start(char *const argv[]) {
    pid_t p = fork();
    if (p == 0) { execv(argv[0], argv); _exit(127); }
    return p;
}

static int run(char *const argv[]) {
    pid_t p = start(argv);
    int st = 0;
    if (p < 0 || waitpid(p, &st, 0) != p) return -1;
    return st;
}

int main(void) {
    mount("proc", "/proc", "proc", 0, 0);
    mount("sysfs", "/sys", "sysfs", 0, 0);
    mount("devtmpfs", "/dev", "devtmpfs", 0, 0);
    mkdir("/dev/pts", 0755);
    mount("devpts", "/dev/pts", "devpts", 0, 0);
    mount("tmpfs", "/run", "tmpfs", 0, "mode=0755");
    mount("tmpfs", "/tmp", "tmpfs", 0, 0);
    mkdir("/run/user", 0755);
    mkdir("/run/user/0", 0700);
    mkdir("/run/udev", 0755);
    say("init: start\n");

    int m = open("/lib/modules/bochs.ko", O_RDONLY | O_CLOEXEC);
    if (m < 0 || syscall(SYS_finit_module, m, "", 0) != 0) say("init: FAIL bochs module\n");
    if (m >= 0) close(m);

    char *udevd[] = {"/usr/lib/systemd/systemd-udevd", "--daemon", 0};
    run(udevd);
    char *trig_s[] = {"/usr/bin/udevadm", "trigger", "--type=subsystems", "--action=add", 0};
    char *trig_d[] = {"/usr/bin/udevadm", "trigger", "--type=devices", "--action=add", 0};
    char *settle[] = {"/usr/bin/udevadm", "settle", 0};
    run(trig_s);
    run(trig_d);
    run(settle);

    char *seatd[] = {"/usr/bin/seatd", 0};
    start(seatd);
    for (int i = 0; i < 2000 && access("/run/seatd.sock", F_OK) != 0; i++) usleep(1000);

    setenv("PATH", "/usr/bin", 1);
    setenv("HOME", "/root", 1);
    setenv("XDG_RUNTIME_DIR", "/run/user/0", 1);
    setenv("LIBSEAT_BACKEND", "seatd", 1);
    setenv("XKB_DEFAULT_LAYOUT", "us", 1);
    char *weston[] = {"/usr/bin/weston", "--backend=drm", "--renderer=pixman",
                      "--config=/etc/weston.ini", 0};
    start(weston);
    say("init: weston started\n");
    for (;;) { if (wait(0) < 0 && errno == ECHILD) pause(); }
}
