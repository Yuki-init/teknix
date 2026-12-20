/* flipprobe: measure vblank rate and legacy page-flip completion rate on a KMS device.
 * Usage: flipprobe /dev/dri/cardN [count]   (run with no compositor on the display) */
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <xf86drm.h>
#include <xf86drmMode.h>

static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }
static int done;
static double ev_ts[1024];
static unsigned ev_seq[1024];
static int nev;
static void flip_handler(int fd, unsigned seq, unsigned s, unsigned us, unsigned crtc, void *data)
{ (void)fd; (void)crtc; (void)data; if (nev < 1024) { ev_ts[nev] = s + us / 1e6; ev_seq[nev] = seq; nev++; } done = 1; }

static void stats(const char *what, double *t, int n)
{
	double mn = 1e9, mx = 0, sum = 0;
	if (getenv("HIST")) {
		int h[12] = {0};
		for (int i = 1; i < n; i++) { int b = (int)((t[i] - t[i-1]) * 1000 / 8.33 + 0.5); h[b > 11 ? 11 : b]++; }
		printf("  hist (x8.33ms bins 0..11+):"); for (int b = 0; b < 12; b++) printf(" %d", h[b]); printf("\n");
	}
	for (int i = 1; i < n; i++) { double d = (t[i] - t[i-1]) * 1000; sum += d; if (d < mn) mn = d; if (d > mx) mx = d; }
	printf("%-28s n=%d avg %.2f ms (%.1f Hz) min %.2f max %.2f\n", what, n - 1, sum / (n - 1), 1000 / (sum / (n - 1)), mn, mx);
}

int main(int argc, char **argv)
{
	int n = argc > 2 ? atoi(argv[2]) : 120;
	int fd = open(argv[1], O_RDWR | O_CLOEXEC);
	if (fd < 0) { perror("open"); return 1; }
	if (drmSetMaster(fd)) perror("drmSetMaster (continuing)");
	drmModeRes *res = drmModeGetResources(fd);
	drmModeConnector *conn = NULL;
	for (int i = 0; i < res->count_connectors; i++) {
		conn = drmModeGetConnector(fd, res->connectors[i]);
		if (conn->connection == DRM_MODE_CONNECTED && conn->count_modes) break;
		drmModeFreeConnector(conn); conn = NULL;
	}
	if (!conn) { fprintf(stderr, "no connector\n"); return 1; }
	drmModeEncoder *enc = drmModeGetEncoder(fd, conn->encoder_id);
	uint32_t crtc_id = enc ? enc->crtc_id : res->crtcs[0];
	int pipe = 0;
	for (int i = 0; i < res->count_crtcs; i++) if (res->crtcs[i] == crtc_id) pipe = i;
	drmModeModeInfo mode = conn->modes[0];
	printf("connector %u crtc %u pipe %d mode %s %u Hz\n", conn->connector_id, crtc_id, pipe, mode.name, mode.vrefresh);

	/* 1: vblank waits */
	double *t = calloc(n, sizeof(double));
	for (int i = 0; i < n; i++) {
		drmVBlank vb = { .request = { .type = DRM_VBLANK_RELATIVE | (pipe ? (pipe << DRM_VBLANK_HIGH_CRTC_SHIFT) : 0), .sequence = 1 } };
		if (drmWaitVBlank(fd, &vb)) { perror("drmWaitVBlank"); break; }
		t[i] = vb.reply.tval_sec + vb.reply.tval_usec / 1e6;
	}
	stats("drmWaitVBlank (kernel ts)", t, n);

	/* 2: page flips between two dumb buffers */
	uint32_t fb[2];
	for (int b = 0; b < 2; b++) {
		struct drm_mode_create_dumb cd = { .width = mode.hdisplay, .height = mode.vdisplay, .bpp = 32 };
		if (drmIoctl(fd, DRM_IOCTL_MODE_CREATE_DUMB, &cd)) { perror("create_dumb"); return 1; }
		if (drmModeAddFB(fd, mode.hdisplay, mode.vdisplay, 24, 32, cd.pitch, cd.handle, &fb[b])) { perror("addfb"); return 1; }
	}
	if (drmModeSetCrtc(fd, crtc_id, fb[0], 0, 0, &conn->connector_id, 1, &mode)) perror("setcrtc");
	drmEventContext ev = { .version = 3, .page_flip_handler2 = flip_handler };
	double *u = calloc(n, sizeof(double)), *call = calloc(n, sizeof(double));
	if (getenv("SWEEP")) {
		/* flip D ms after a flip completes; report how many vblanks later it lands */
		for (int d = 0; d <= 16; d += 1) {
			int hist[4] = {0}, k;
			for (k = 0; k < 20; k++) {
				done = 0;
				if (drmModePageFlip(fd, crtc_id, fb[k & 1], DRM_MODE_PAGE_FLIP_EVENT, NULL)) { perror("pf"); return 1; }
				while (!done) drmHandleEvent(fd, &ev);
				double tv = now();
				while ((now() - tv) * 1000 < d) ;
				done = 0;
				if (drmModePageFlip(fd, crtc_id, fb[(k + 1) & 1], DRM_MODE_PAGE_FLIP_EVENT, NULL)) { perror("pf"); return 1; }
				while (!done) drmHandleEvent(fd, &ev);
				double lat = (now() - tv) * 1000;
				int v = (int)(lat / 16.7 + 0.5); hist[v > 3 ? 3 : v]++;
			}
			printf("flip issued %2d ms after vblank: lands after 1 vblank %2d, 2 vblanks %2d, 3+ %d\n", d, hist[1] + hist[0], hist[2], hist[3]);
		}
		return 0;
	}
	for (int i = 0; i < n; i++) {
		done = 0;
		double c0 = now();
		if (drmModePageFlip(fd, crtc_id, fb[(i + 1) & 1], DRM_MODE_PAGE_FLIP_EVENT, NULL)) { perror("pageflip"); break; }
		call[i] = (now() - c0) * 1000;
		while (!done) drmHandleEvent(fd, &ev);
		u[i] = now();
	}
	stats("pageflip event (user clock)", u, n);
	stats("pageflip event (kernel ts)", ev_ts, nev);
	int skips = 0; for (int i = 1; i < nev; i++) skips += ev_seq[i] - ev_seq[i-1] - 1;
	double cs = 0, cm = 0; for (int i = 0; i < n; i++) { cs += call[i]; if (call[i] > cm) cm = call[i]; }
	printf("vblank seq skipped between flips: %d over %d flips; flip ioctl avg %.2f ms max %.2f\n", skips, nev - 1, cs / n, cm);
	return 0;
}
