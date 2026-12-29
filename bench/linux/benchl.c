// benchl — the speed battery of future.md §4.7, the Linux side.
//
// The same operations as userspace/tests/benchc.cst, one for one: see there for
// what each one is. Run as /init of a minimal initramfs by
// scripts/bench-vs-linux.sh, in the same QEMU as causticos (same cpus, same
// memory, KVM), and it prints the same lines on the serial console.
//
// Static (musl), so the initramfs holds this file, /true, and nothing else.
#define _GNU_SOURCE
#include <fcntl.h>
#include <pthread.h>
#include <sched.h>
#include <spawn.h>
#include <stdint.h>
#include <sys/mman.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define ROUNDS 7
#define FILE_BYTES 4096

static int64_t samples[16];
static int console = 1;

static int64_t now_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000000000 + ts.tv_nsec;
}

static void say(const char *s) { (void)!write(console, s, strlen(s)); }

static void report(const char *name, int64_t n) {
    for (int i = 1; i < ROUNDS; i++) {
        int64_t v = samples[i];
        int j = i - 1;
        while (j >= 0 && samples[j] > v) { samples[j + 1] = samples[j]; j--; }
        samples[j + 1] = v;
    }
    char b[160];
    snprintf(b, sizeof b, "bench: %s median_ns=%lld best_ns=%lld n=%lld\n", name,
             (long long)samples[ROUNDS / 2], (long long)samples[0], (long long)n);
    say(b);
}

static void fail(const char *what) {
    char b[96];
    snprintf(b, sizeof b, "bench: FAIL %s\n", what);
    say(b);
    for (;;) pause();
}

static int read_all(int fd, void *p, size_t n) {
    size_t got = 0;
    while (got < n) {
        ssize_t r = read(fd, (char *)p + got, n - got);
        if (r <= 0) return -1;
        got += (size_t)r;
    }
    return 0;
}

// Two pipes make one duplex channel; [0] reads what the peer wrote.
struct duplex { int rd, wr; };

static void echo_loop(struct duplex d) {
    char b[8];
    for (;;) {
        if (read_all(d.rd, b, 8) < 0) return;
        if (write(d.wr, b, 8) != 8) return;
    }
}

static void *echo_thread(void *arg) { echo_loop(*(struct duplex *)arg); return 0; }

static int bounce(struct duplex d, int64_t n) {
    for (int r = 0; r < ROUNDS; r++) {
        int64_t t0 = now_ns();
        for (int64_t k = 0; k < n; k++) {
            int64_t v = r * n + k, back;
            if (write(d.wr, &v, 8) != 8) return 1;
            if (read_all(d.rd, &back, 8) < 0) return 1;
            if (back != v) return 1;
        }
        samples[r] = (now_ns() - t0) / n;
    }
    return 0;
}

#define PAR 4
#define PAR_N 20000
static void *stat_worker(void *arg) {
    (void)arg;
    struct stat st;
    intptr_t ok = 1;
    for (int64_t k = 0; k < PAR_N; k++)
        if (stat("/bench.dat", &st)) ok = 0;
    return (void *)ok;
}

/* io_uring by hand: musl ships no <linux/io_uring.h>. The layouts are the
 * kernel's ABI (include/uapi/linux/io_uring.h), unchanged since 5.1. */
struct uring_sq_off { uint32_t head, tail, ring_mask, ring_entries, flags, dropped, array, resv1; uint64_t user_addr; };
struct uring_cq_off { uint32_t head, tail, ring_mask, ring_entries, overflow, cqes, flags, resv1; uint64_t user_addr; };
struct uring_params {
    uint32_t sq_entries, cq_entries, flags, sq_thread_cpu, sq_thread_idle, features, wq_fd, resv[3];
    struct uring_sq_off sq_off;
    struct uring_cq_off cq_off;
};
struct uring_sqe {
    uint8_t opcode, flags; uint16_t ioprio; int32_t fd;
    uint64_t off, addr; uint32_t len, rw_flags; uint64_t user_data;
    uint16_t buf_index, personality; int32_t splice_fd_in; uint64_t pad[2];
};
struct uring_cqe { uint64_t user_data; int32_t res; uint32_t flags; };
struct uring {
    int fd;
    unsigned *sq_head, *sq_tail, *sq_mask, *sq_array, *cq_head, *cq_tail, *cq_mask;
    struct uring_sqe *sqes;
    struct uring_cqe *cqes;
    unsigned tail;
};
#define URING_OP_NOP 0
#define URING_OP_READ 22
static int uring_init(struct uring *u, unsigned entries) {
    struct uring_params p;
    memset(&p, 0, sizeof p);
    u->fd = (int)syscall(425, entries, &p);              /* io_uring_setup */
    if (u->fd < 0) return -1;
    size_t sql = p.sq_off.array + p.sq_entries * 4, cql = p.cq_off.cqes + p.cq_entries * sizeof(struct uring_cqe);
    size_t len = sql > cql ? sql : cql;                  /* IORING_FEAT_SINGLE_MMAP: one map for both */
    char *sq = mmap(0, len, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_POPULATE, u->fd, 0);
    void *sqes = mmap(0, p.sq_entries * sizeof(struct uring_sqe), PROT_READ | PROT_WRITE,
                      MAP_SHARED | MAP_POPULATE, u->fd, 0x10000000);
    if (sq == MAP_FAILED || sqes == MAP_FAILED) return -1;
    u->sq_head = (unsigned *)(sq + p.sq_off.head);  u->sq_tail = (unsigned *)(sq + p.sq_off.tail);
    u->sq_mask = (unsigned *)(sq + p.sq_off.ring_mask); u->sq_array = (unsigned *)(sq + p.sq_off.array);
    u->cq_head = (unsigned *)(sq + p.cq_off.head);  u->cq_tail = (unsigned *)(sq + p.cq_off.tail);
    u->cq_mask = (unsigned *)(sq + p.cq_off.ring_mask);
    u->cqes = (struct uring_cqe *)(sq + p.cq_off.cqes);
    u->sqes = sqes;
    u->tail = *u->sq_tail;
    return 0;
}
static void uring_prep(struct uring *u, int op, int fd, void *addr, unsigned len, uint64_t off, uint64_t ud) {
    unsigned i = u->tail & *u->sq_mask;
    struct uring_sqe *e = &u->sqes[i];
    memset(e, 0, sizeof *e);
    e->opcode = (uint8_t)op; e->fd = fd; e->addr = (uint64_t)(uintptr_t)addr; e->len = len; e->off = off; e->user_data = ud;
    u->sq_array[i] = i;
    u->tail++;
}
/* Submit what was prepped and wait for `n` completions; drain them. 0 or -1. */
static int uring_batch(struct uring *u, unsigned n, int want) {
    __atomic_store_n(u->sq_tail, u->tail, __ATOMIC_RELEASE);
    if (syscall(426, u->fd, n, n, 1 /* GETEVENTS */, 0, 0) < 0) return -1;   /* io_uring_enter */
    unsigned h = *u->cq_head, got = 0;
    while (got < n) {
        unsigned t = __atomic_load_n(u->cq_tail, __ATOMIC_ACQUIRE);
        while (h != t && got < n) {
            if (u->cqes[h & *u->cq_mask].res != want) return -1;
            h++; got++;
        }
        if (got < n && syscall(426, u->fd, 0, n - got, 1, 0, 0) < 0) return -1;
    }
    __atomic_store_n(u->cq_head, h, __ATOMIC_RELEASE);
    return 0;
}

static void make_pair(struct duplex *mine, struct duplex *peer) {
    int a[2], b[2];
    if (pipe(a) || pipe(b)) fail("pipe");
    mine->rd = a[0]; peer->wr = a[1];
    peer->rd = b[0]; mine->wr = b[1];
}

int main(int argc, char **argv) {
    (void)argc; (void)argv;
    mount("devtmpfs", "/dev", "devtmpfs", 0, 0);
    mount("proc", "/proc", "proc", 0, 0);
    int c = open("/dev/ttyS0", O_WRONLY);
    if (c >= 0) console = c;
    say("bench: start\n");

    {   // syscall
        int64_t n = 200000;
        for (int r = 0; r < ROUNDS; r++) {
            int64_t t0 = now_ns();
            for (int64_t k = 0; k < n; k++) syscall(SYS_getpid);
            samples[r] = (now_ns() - t0) / n;
        }
        report("syscall", n);
    }
    {   // yield
        int64_t n = 100000;
        for (int r = 0; r < ROUNDS; r++) {
            int64_t t0 = now_ns();
            for (int64_t k = 0; k < n; k++) sched_yield();
            samples[r] = (now_ns() - t0) / n;
        }
        report("yield", n);
    }
    {   // thread_rt
        struct duplex mine, peer;
        make_pair(&mine, &peer);
        pthread_t th;
        if (pthread_create(&th, 0, echo_thread, &peer)) fail("thread");
        if (bounce(mine, 20000)) fail("thread_rt");
        report("thread_rt", 20000);
        close(mine.wr);
        pthread_join(th, 0);
    }
    {   // proc_rt
        struct duplex mine, peer;
        make_pair(&mine, &peer);
        pid_t pid = fork();
        if (pid == 0) {
            close(mine.rd); close(mine.wr);
            echo_loop(peer);
            _exit(0);
        }
        close(peer.rd); close(peer.wr);
        if (bounce(mine, 20000)) fail("proc_rt");
        report("proc_rt", 20000);
        close(mine.wr);
        waitpid(pid, 0, 0);
    }
    {   // the file
        char b[FILE_BYTES];
        for (int i = 0; i < FILE_BYTES; i++) b[i] = (char)(i & 255);
        int fd = open("/bench.dat", O_WRONLY | O_CREAT | O_TRUNC, 0644);
        if (fd < 0 || write(fd, b, FILE_BYTES) != FILE_BYTES) fail("make_file");
        close(fd);
    }
    {   // open_read
        char b[FILE_BYTES];
        int64_t n = 5000;
        for (int r = 0; r < ROUNDS; r++) {
            int64_t t0 = now_ns();
            for (int64_t k = 0; k < n; k++) {
                int fd = open("/bench.dat", O_RDONLY);
                if (fd < 0 || read_all(fd, b, FILE_BYTES) < 0) fail("open_read");
                close(fd);
            }
            samples[r] = (now_ns() - t0) / n;
        }
        if (b[300] != (char)(300 & 255)) fail("open_read content");
        report("open_read", n);
    }
    {   // read_4k
        char b[FILE_BYTES];
        int fd = open("/bench.dat", O_RDONLY);
        int64_t n = 20000;
        for (int r = 0; r < ROUNDS; r++) {
            int64_t t0 = now_ns();
            for (int64_t k = 0; k < n; k++) {
                lseek(fd, 0, SEEK_SET);
                if (read(fd, b, FILE_BYTES) != FILE_BYTES) fail("read_4k");
            }
            samples[r] = (now_ns() - t0) / n;
        }
        close(fd);
        report("read_4k", n);
    }
    {   // ring_nop and ring_read_4k: batches of 32 through io_uring
        struct uring u;
        if (uring_init(&u, 64)) fail("io_uring");
        int64_t n = 64000;
        for (int r = 0; r < ROUNDS; r++) {
            int64_t t0 = now_ns();
            for (int64_t k = 0; k < n; k += 32) {
                for (int j = 0; j < 32; j++) uring_prep(&u, URING_OP_NOP, -1, 0, 0, 0, (uint64_t)j);
                if (uring_batch(&u, 32, 0)) fail("ring_nop");
            }
            samples[r] = (now_ns() - t0) / n;
        }
        report("ring_nop", n);
        static char rb[32][FILE_BYTES];
        int fd = open("/bench.dat", O_RDONLY);
        n = 20000;
        for (int r = 0; r < ROUNDS; r++) {
            int64_t t0 = now_ns();
            for (int64_t k = 0; k < n; k += 32) {
                for (int j = 0; j < 32; j++) uring_prep(&u, URING_OP_READ, fd, rb[j], FILE_BYTES, 0, (uint64_t)j);
                if (uring_batch(&u, 32, FILE_BYTES)) fail("ring_read_4k");
            }
            samples[r] = (now_ns() - t0) / n;
        }
        close(fd);
        report("ring_read_4k", n);
    }
    {   // stat
        struct stat st;
        int64_t n = 20000;
        for (int r = 0; r < ROUNDS; r++) {
            int64_t t0 = now_ns();
            for (int64_t k = 0; k < n; k++)
                if (stat("/bench.dat", &st)) fail("stat");
            samples[r] = (now_ns() - t0) / n;
        }
        if (st.st_size != FILE_BYTES) fail("stat size");
        report("stat", n);
    }
    {   // stat_par
        for (int r = 0; r < ROUNDS; r++) {
            pthread_t th[PAR];
            int64_t t0 = now_ns();
            for (int i = 0; i < PAR; i++)
                if (pthread_create(&th[i], 0, stat_worker, 0)) fail("thread");
            for (int i = 0; i < PAR; i++) {
                void *ok;
                pthread_join(th[i], &ok);
                if (!ok) fail("stat_par");
            }
            samples[r] = (now_ns() - t0) / (PAR * PAR_N);
        }
        report("stat_par", PAR * PAR_N);
    }
    {   // spawn_wait
        char *av[] = {"true", 0};
        char *ev[] = {0};
        int64_t n = 200;
        for (int r = 0; r < ROUNDS; r++) {
            int64_t t0 = now_ns();
            for (int64_t k = 0; k < n; k++) {
                pid_t pid;
                if (posix_spawn(&pid, "/true", 0, 0, av, ev)) fail("spawn");
                int st;
                if (waitpid(pid, &st, 0) != pid || st != 0) fail("wait");
            }
            samples[r] = (now_ns() - t0) / n;
        }
        report("spawn_wait", n);
    }
    {   // mem_8m: mapped, every page written, unmapped
        size_t len = 8u << 20;
        int64_t n = 40;
        for (int r = 0; r < ROUNDS; r++) {
            int64_t t0 = now_ns();
            for (int64_t k = 0; k < n; k++) {
                char *p = mmap(0, len, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
                if (p == MAP_FAILED) fail("mmap");
                for (size_t off = 0; off < len; off += 4096) p[off] = 1;
                if (munmap(p, len)) fail("munmap");
            }
            samples[r] = (now_ns() - t0) / n;
        }
        report("mem_8m", n);
    }
    {   // walk_64m: random 8-byte reads over 64 MiB
        size_t len = 64u << 20;
        uint64_t *p = mmap(0, len, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_POPULATE, -1, 0);
        if (p == MAP_FAILED) fail("mmap");
        int64_t n = 1000000;
        uint64_t x = 88172645463325252ull, sum = 0;
        for (int r = 0; r < ROUNDS; r++) {
            int64_t t0 = now_ns();
            for (int64_t k = 0; k < n; k++) {
                x ^= x << 13; x ^= x >> 7; x ^= x << 17;
                sum += *(uint64_t *)((char *)p + (x & 0x3FFFFF8));
            }
            samples[r] = (now_ns() - t0) / n;
        }
        munmap(p, len);
        if (sum) fail("walk");
        report("walk_64m", n);
    }
    say("bench: DONE\n");
    for (;;) pause();
}
