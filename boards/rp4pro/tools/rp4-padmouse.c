// SPDX-License-Identifier: GPL-2.0-only
/*
 * rp4-padmouse: drive the desktop with the RP4 Pro's built-in gamepad.
 * Reads the "Retroid Pocket Controller" evdev device and feeds a uinput mouse + keyboard.
 * The pad is not grabbed (games still see it); teknix-desktop-session starts it with every desktop
 * (DESKTOP_HELPERS in /etc/teknix/desktop.d/50-rp4pro.sh). What the Super combinations do is the desktop's
 * choice: Omarchy has them, TekNix's Xfce and labwc configs (desktops/skel) bind them the same way.
 *
 *   left stick      pointer (speed grows with deflection; hold R2 for fine/slow)
 *   right stick     scroll (vertical + horizontal)
 *   A (south)       left click        B (east)   right click
 *   X (north)       Enter             Y (west)   toggle on-screen keyboard (teknix-osk)
 *   d-pad           arrow keys        L1 / R1    Super+Shift+Tab / Super+Tab (windows, workspaces)
 *   Select          Escape            Start      Super+Space (menu)
 *   Home            Super+W (close window)       L3         middle click
 *                   Start and Home act when let go after a short press: held, they belong to the
 *                   volume key shortcuts (teknix-hotkeys)
 *   L2 (held)       Super (modifier, for combos with d-pad / A)
 *
 * Build: cc -O2 -Wall -o rp4-padmouse rp4-padmouse.c -lm
 */
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <linux/uinput.h>
#include <math.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

#define PAD_NAME "Retroid Pocket Controller"
#define STICK_MAX 1400.0
#define DEADZONE 0.12
#define TRIG_MAX 1500
#define TICK_MS 8
#define TAP_MS 400

static int ufd = -1;

static void emit(int type, int code, int val)
{
	struct input_event ev = { .type = type, .code = code, .value = val };
	if (write(ufd, &ev, sizeof(ev)) < 0)
		perror("uinput write");
}

static void syn(void) { emit(EV_SYN, SYN_REPORT, 0); }

static void key(int code, int val) { emit(EV_KEY, code, val); syn(); }

static void combo(const int *codes, int n)
{
	for (int i = 0; i < n; i++)
		emit(EV_KEY, codes[i], 1);
	syn();
	for (int i = n - 1; i >= 0; i--)
		emit(EV_KEY, codes[i], 0);
	syn();
}

static int find_pad(void)
{
	DIR *d = opendir("/dev/input");
	struct dirent *e;
	char path[300], name[256];
	int fd;

	if (!d)
		return -1;
	while ((e = readdir(d))) {
		if (strncmp(e->d_name, "event", 5))
			continue;
		snprintf(path, sizeof(path), "/dev/input/%s", e->d_name);
		fd = open(path, O_RDONLY | O_NONBLOCK);
		if (fd < 0)
			continue;
		if (ioctl(fd, EVIOCGNAME(sizeof(name)), name) > 0 && !strcmp(name, PAD_NAME)) {
			closedir(d);
			return fd;
		}
		close(fd);
	}
	closedir(d);
	return -1;
}

static int setup_uinput(void)
{
	static const int keys[] = { BTN_LEFT, BTN_RIGHT, BTN_MIDDLE, KEY_ENTER, KEY_ESC, KEY_UP,
		KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_LEFTMETA, KEY_LEFTSHIFT, KEY_TAB, KEY_SPACE, KEY_W };
	struct uinput_setup us = { .id = { .bustype = BUS_VIRTUAL, .vendor = 0x7270, .product = 0x0004 } };
	int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);

	if (fd < 0)
		return -1;
	ioctl(fd, UI_SET_EVBIT, EV_KEY);
	ioctl(fd, UI_SET_EVBIT, EV_REL);
	for (unsigned i = 0; i < sizeof(keys) / sizeof(keys[0]); i++)
		ioctl(fd, UI_SET_KEYBIT, keys[i]);
	ioctl(fd, UI_SET_RELBIT, REL_X);
	ioctl(fd, UI_SET_RELBIT, REL_Y);
	ioctl(fd, UI_SET_RELBIT, REL_WHEEL);
	ioctl(fd, UI_SET_RELBIT, REL_HWHEEL);
	ioctl(fd, UI_SET_RELBIT, REL_WHEEL_HI_RES);
	ioctl(fd, UI_SET_RELBIT, REL_HWHEEL_HI_RES);
	strcpy(us.name, "RP4 Pro pad mouse");
	if (ioctl(fd, UI_DEV_SETUP, &us) < 0 || ioctl(fd, UI_DEV_CREATE) < 0) {
		close(fd);
		return -1;
	}
	return fd;
}

static double norm(int v)
{
	double x = v / STICK_MAX;

	if (x > 1) x = 1;
	if (x < -1) x = -1;
	if (fabs(x) < DEADZONE)
		return 0;
	return (x - copysign(DEADZONE, x)) / (1 - DEADZONE);
}

static void osk_toggle(void)
{
	if (system("teknix-osk >/dev/null 2>&1") != 0)
		fprintf(stderr, "rp4-padmouse: no on-screen keyboard here\n");
}

/* a short press: true when the button is let go soon after it went down. ev's own time, so a slow loop is no matter */
static int tap(const struct input_event *ev, long long *down)
{
	long long now = ev->input_event_sec * 1000LL + ev->input_event_usec / 1000;

	if (ev->value) {
		*down = now;
		return 0;
	}
	return now - *down < TAP_MS;
}

int main(void)
{
	int pfd, lx = 0, ly = 0, rx = 0, ry = 0, r2 = 0, super = 0;
	long long start_down = 0, home_down = 0;
	double accx = 0, accy = 0, accw = 0, acch = 0;

	ufd = setup_uinput();
	if (ufd < 0) {
		perror("uinput");
		return 1;
	}
	for (;;) {
		pfd = find_pad();
		if (pfd < 0) {
			sleep(1);
			continue;
		}
		fprintf(stderr, "rp4-padmouse: using %s\n", PAD_NAME);
		for (;;) {
			struct pollfd p = { .fd = pfd, .events = POLLIN };
			struct input_event ev;
			int r = poll(&p, 1, TICK_MS);

			if (r < 0 && errno != EINTR)
				break;
			if (r > 0) {
				ssize_t n;
				while ((n = read(pfd, &ev, sizeof(ev))) == sizeof(ev)) {
					if (ev.type == EV_ABS) {
						switch (ev.code) {
						case ABS_X: lx = ev.value; break;
						case ABS_Y: ly = ev.value; break;
						case ABS_RX: rx = ev.value; break;
						case ABS_RY: ry = ev.value; break;
						case ABS_RZ: r2 = ev.value; break;
						case ABS_Z: {
							int s = ev.value > TRIG_MAX / 2;
							if (s != super) { super = s; key(KEY_LEFTMETA, s); }
							break; }
						}
					} else if (ev.type == EV_KEY && ev.value != 2) {
						int v = ev.value;
						switch (ev.code) {
						case BTN_SOUTH: key(BTN_LEFT, v); break;
						case BTN_EAST: key(BTN_RIGHT, v); break;
						case BTN_THUMBL: key(BTN_MIDDLE, v); break;
						case BTN_NORTH: key(KEY_ENTER, v); break;
						case BTN_SELECT: key(KEY_ESC, v); break;
						case BTN_DPAD_UP: key(KEY_UP, v); break;
						case BTN_DPAD_DOWN: key(KEY_DOWN, v); break;
						case BTN_DPAD_LEFT: key(KEY_LEFT, v); break;
						case BTN_DPAD_RIGHT: key(KEY_RIGHT, v); break;
						case BTN_WEST: if (v) osk_toggle(); break;
						case BTN_START: if (tap(&ev, &start_down)) combo((int[]){ KEY_LEFTMETA, KEY_SPACE }, 2); break;
						case BTN_MODE: if (tap(&ev, &home_down)) combo((int[]){ KEY_LEFTMETA, KEY_W }, 2); break;
						case BTN_TR: if (v) combo((int[]){ KEY_LEFTMETA, KEY_TAB }, 2); break;
						case BTN_TL: if (v) combo((int[]){ KEY_LEFTMETA, KEY_LEFTSHIFT, KEY_TAB }, 3); break;
						}
					}
				}
				if (n < 0 && errno != EAGAIN)
					break;	/* device gone */
			}
			/* pointer: cubic response, up to ~1400 px/s; R2 held = 1/4 speed */
			double x = norm(lx), y = norm(ly), sp = 11.0 * (r2 > TRIG_MAX / 2 ? 0.25 : 1);
			accx += sp * x * fabs(x) * fabs(x) + sp * 0.25 * x;
			accy += sp * y * fabs(y) * fabs(y) + sp * 0.25 * y;
			double wy = -norm(ry), wx = norm(rx);
			accw += wy * fabs(wy) * 18;	/* hi-res units (120 per notch) */
			acch += wx * fabs(wx) * 18;
			int dx = (int)accx, dy = (int)accy, dw = (int)accw, dh = (int)acch;
			if (dx || dy || dw || dh) {
				if (dx) emit(EV_REL, REL_X, dx);
				if (dy) emit(EV_REL, REL_Y, dy);
				if (dw) {
					emit(EV_REL, REL_WHEEL_HI_RES, dw);
					static int wrem;
					wrem += dw;
					if (abs(wrem) >= 120) { emit(EV_REL, REL_WHEEL, wrem / 120); wrem %= 120; }
				}
				if (dh) {
					emit(EV_REL, REL_HWHEEL_HI_RES, dh);
					static int hrem;
					hrem += dh;
					if (abs(hrem) >= 120) { emit(EV_REL, REL_HWHEEL, hrem / 120); hrem %= 120; }
				}
				syn();
				accx -= dx; accy -= dy; accw -= dw; acch -= dh;
			}
		}
		close(pfd);
		fprintf(stderr, "rp4-padmouse: pad lost, waiting\n");
	}
}
