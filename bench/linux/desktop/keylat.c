// keylat.c — key to screen, the Linux side: a Wayland window that changes
// colour on every key press and says so on the serial line once the frame that
// shows it is on the screen (wp_presentation's "presented"). The host times
// from the key it injected to that line; userspace/tests/keylat.cst is the
// same program for causticos, timed the same way.
//
// Also says "keylat: ready" when its first frame is on the screen: the end of
// boot-to-desktop on this side.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <linux/input-event-codes.h>
#include <wayland-client.h>
#include "xdg-shell-client-protocol.h"
#include "presentation-time-client-protocol.h"

#define W 640
#define H 400

static struct wl_compositor *compositor;
static struct wl_shm *shm;
static struct wl_seat *seat;
static struct xdg_wm_base *wm_base;
static struct wp_presentation *presentation;
static struct wl_surface *surface;
static struct wl_buffer *bufs[2];
static uint32_t *pix[2];
static int busy[2];
static int next_buf;
static int configured, ready_said;
static uint32_t colour = 0x00202a36;
static int serial_fd = -1;

static void say(const char *s) {
    if (serial_fd >= 0) (void)!write(serial_fd, s, strlen(s));
}

static void buf_release(void *d, struct wl_buffer *b) {
    (void)b;
    busy[(intptr_t)d] = 0;
}
static const struct wl_buffer_listener buf_listener = { buf_release };

static void fb_sync_output(void *d, struct wp_presentation_feedback *f, struct wl_output *o) {
    (void)d; (void)f; (void)o;
}
static void fb_presented(void *d, struct wp_presentation_feedback *f, uint32_t sh, uint32_t sl,
                         uint32_t ns, uint32_t refresh, uint32_t sqh, uint32_t sql, uint32_t flags) {
    (void)sh; (void)sl; (void)ns; (void)refresh; (void)sqh; (void)sql; (void)flags;
    if ((intptr_t)d == 0) {
        if (!ready_said) { say("keylat: ready\n"); ready_said = 1; }
    } else {
        say("keylat: shown\n");
    }
    wp_presentation_feedback_destroy(f);
}
static void fb_discarded(void *d, struct wp_presentation_feedback *f) {
    // Replaced by a later frame before it reached the screen: that one reports.
    (void)d;
    wp_presentation_feedback_destroy(f);
}
static const struct wp_presentation_feedback_listener fb_listener = {
    fb_sync_output, fb_presented, fb_discarded,
};

// Fill a free buffer with the colour and commit it, asking to hear when it is
// on the screen. `key` = 0 for the first frame, 1 for one answering a key.
static void draw(int key) {
    int b = next_buf;
    if (busy[b]) b = 1 - b;
    if (busy[b]) return;                 // both held: the compositor is behind; the next key redraws
    for (int i = 0; i < W * H; i++) pix[b][i] = colour;
    busy[b] = 1;
    next_buf = 1 - b;
    wl_surface_attach(surface, bufs[b], 0, 0);
    wl_surface_damage_buffer(surface, 0, 0, W, H);
    struct wp_presentation_feedback *f = wp_presentation_feedback(presentation, surface);
    wp_presentation_feedback_add_listener(f, &fb_listener, (void *)(intptr_t)key);
    wl_surface_commit(surface);
}

static void kb_keymap(void *d, struct wl_keyboard *k, uint32_t fmt, int32_t fd, uint32_t size) {
    (void)d; (void)k; (void)fmt; (void)size;
    close(fd);
}
static void kb_enter(void *d, struct wl_keyboard *k, uint32_t s, struct wl_surface *sf, struct wl_array *keys) {
    (void)d; (void)k; (void)s; (void)sf; (void)keys;
}
static void kb_leave(void *d, struct wl_keyboard *k, uint32_t s, struct wl_surface *sf) {
    (void)d; (void)k; (void)s; (void)sf;
}
static void kb_key(void *d, struct wl_keyboard *k, uint32_t s, uint32_t t, uint32_t key, uint32_t state) {
    (void)d; (void)k; (void)s; (void)t; (void)key;
    if (state != WL_KEYBOARD_KEY_STATE_PRESSED) return;
    colour ^= 0x00ffffff;
    draw(1);
}
static void kb_mods(void *d, struct wl_keyboard *k, uint32_t s, uint32_t a, uint32_t b, uint32_t c, uint32_t g) {
    (void)d; (void)k; (void)s; (void)a; (void)b; (void)c; (void)g;
}
static void kb_repeat(void *d, struct wl_keyboard *k, int32_t r, int32_t dl) {
    (void)d; (void)k; (void)r; (void)dl;
}
static const struct wl_keyboard_listener kb_listener = {
    kb_keymap, kb_enter, kb_leave, kb_key, kb_mods, kb_repeat,
};

static void seat_caps(void *d, struct wl_seat *s, uint32_t caps) {
    (void)d;
    static struct wl_keyboard *kb;
    if ((caps & WL_SEAT_CAPABILITY_KEYBOARD) && !kb) {
        kb = wl_seat_get_keyboard(s);
        wl_keyboard_add_listener(kb, &kb_listener, 0);
    }
}
static void seat_name(void *d, struct wl_seat *s, const char *n) { (void)d; (void)s; (void)n; }
static const struct wl_seat_listener seat_listener = { seat_caps, seat_name };

static void ping(void *d, struct xdg_wm_base *b, uint32_t s) { (void)d; xdg_wm_base_pong(b, s); }
static const struct xdg_wm_base_listener base_listener = { ping };

static void xs_configure(void *d, struct xdg_surface *xs, uint32_t s) {
    (void)d;
    xdg_surface_ack_configure(xs, s);
    if (!configured) { configured = 1; draw(0); }
}
static const struct xdg_surface_listener xs_listener = { xs_configure };

static void tl_configure(void *d, struct xdg_toplevel *t, int32_t w, int32_t h, struct wl_array *st) {
    (void)d; (void)t; (void)w; (void)h; (void)st;
}
static void tl_close(void *d, struct xdg_toplevel *t) { (void)d; (void)t; exit(0); }
static void tl_bounds(void *d, struct xdg_toplevel *t, int32_t w, int32_t h) { (void)d; (void)t; (void)w; (void)h; }
static void tl_caps(void *d, struct xdg_toplevel *t, struct wl_array *c) { (void)d; (void)t; (void)c; }
static const struct xdg_toplevel_listener tl_listener = { tl_configure, tl_close, tl_bounds, tl_caps };

static void global(void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t ver) {
    (void)d;
    if (!strcmp(iface, wl_compositor_interface.name))
        compositor = wl_registry_bind(r, name, &wl_compositor_interface, 4);
    else if (!strcmp(iface, wl_shm_interface.name))
        shm = wl_registry_bind(r, name, &wl_shm_interface, 1);
    else if (!strcmp(iface, wl_seat_interface.name)) {
        seat = wl_registry_bind(r, name, &wl_seat_interface, ver < 5 ? ver : 5);
        wl_seat_add_listener(seat, &seat_listener, 0);
    } else if (!strcmp(iface, xdg_wm_base_interface.name)) {
        wm_base = wl_registry_bind(r, name, &xdg_wm_base_interface, 1);
        xdg_wm_base_add_listener(wm_base, &base_listener, 0);
    } else if (!strcmp(iface, wp_presentation_interface.name))
        presentation = wl_registry_bind(r, name, &wp_presentation_interface, 1);
}
static void global_remove(void *d, struct wl_registry *r, uint32_t n) { (void)d; (void)r; (void)n; }
static const struct wl_registry_listener reg_listener = { global, global_remove };

int main(void) {
    serial_fd = open("/dev/ttyS0", O_WRONLY | O_NOCTTY);
    struct wl_display *dpy = wl_display_connect(0);
    if (!dpy) { say("keylat: FAIL no display\n"); return 1; }
    struct wl_registry *reg = wl_display_get_registry(dpy);
    wl_registry_add_listener(reg, &reg_listener, 0);
    wl_display_roundtrip(dpy);
    if (!compositor || !shm || !wm_base || !presentation) { say("keylat: FAIL globals\n"); return 1; }

    int fd = memfd_create("keylat", MFD_CLOEXEC);
    size_t one = (size_t)W * H * 4;
    if (fd < 0 || ftruncate(fd, (off_t)(one * 2))) { say("keylat: FAIL shm\n"); return 1; }
    uint8_t *mem = mmap(0, one * 2, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    if (mem == MAP_FAILED) { say("keylat: FAIL mmap\n"); return 1; }
    struct wl_shm_pool *pool = wl_shm_create_pool(shm, fd, (int32_t)(one * 2));
    for (int b = 0; b < 2; b++) {
        bufs[b] = wl_shm_pool_create_buffer(pool, (int32_t)(b * one), W, H, W * 4, WL_SHM_FORMAT_XRGB8888);
        wl_buffer_add_listener(bufs[b], &buf_listener, (void *)(intptr_t)b);
        pix[b] = (uint32_t *)(mem + b * one);
    }

    surface = wl_compositor_create_surface(compositor);
    struct xdg_surface *xs = xdg_wm_base_get_xdg_surface(wm_base, surface);
    xdg_surface_add_listener(xs, &xs_listener, 0);
    struct xdg_toplevel *tl = xdg_surface_get_toplevel(xs);
    xdg_toplevel_add_listener(tl, &tl_listener, 0);
    xdg_toplevel_set_title(tl, "keylat");
    wl_surface_commit(surface);

    while (wl_display_dispatch(dpy) != -1) {}
    return 0;
}
