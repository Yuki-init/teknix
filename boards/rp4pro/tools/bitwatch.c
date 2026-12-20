/* bitwatch ADDR SECONDS: busy-poll a 32-bit register, count 0->1 edges of each bit and the
 * spacing of bit-edge events (catches ISR-cleared status bits most of the time). */
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>
#include <time.h>
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }
int main(int argc, char **argv)
{
	unsigned long a = strtoul(argv[1], 0, 0); double secs = argc > 2 ? atof(argv[2]) : 2;
	int fd = open("/dev/mem", O_RDONLY | O_SYNC);
	volatile uint32_t *r = mmap(0, 0x1000, PROT_READ, MAP_SHARED, fd, a & ~0xfffUL);
	if (r == MAP_FAILED) { perror("mmap"); return 1; }
	r += (a & 0xfff) / 4;
	unsigned cnt[32] = {0}; double rise[32] = {0}, hsum[32] = {0}, hmin[32], hmax[32] = {0}; double first[32], last[32], mind[32], maxd[32];
	for (int b = 0; b < 32; b++) { hmin[b] = 1e9; first[b] = last[b] = 0; mind[b] = 1e9; maxd[b] = 0; }
	uint32_t prev = *r; double t0 = now(), t; unsigned long polls = 0;
	while ((t = now()) - t0 < secs) {
		uint32_t v = *r, up = v & ~prev, dn = prev & ~v; polls++;
		for (int b = 0; dn; b++, dn >>= 1) if ((dn & 1) && rise[b] > 0) {
			double h = (t - rise[b]) * 1e6; hsum[b] += h; if (h < hmin[b]) hmin[b] = h; if (h > hmax[b]) hmax[b] = h; rise[b] = 0;
		}
		for (int b = 0, u = up; u; b++, u >>= 1) if (u & 1) rise[b] = t;
		for (int b = 0; up; b++, up >>= 1) if (up & 1) {
			if (cnt[b]) { double d = (t - last[b]) * 1000; if (d < mind[b]) mind[b] = d; if (d > maxd[b]) maxd[b] = d; }
			else first[b] = t;
			last[b] = t; cnt[b]++;
		}
		prev = v;
	}
	printf("%lu polls (%.1f us/poll), final 0x%08x\n", polls, secs * 1e6 / polls, prev);
	for (int b = 0; b < 32; b++) if (cnt[b])
		printf("bit %2d: %5u edges  %.1f/s  spacing min %.2f max %.2f ms  avg %.2f\n", b, cnt[b], cnt[b] / secs,
		       mind[b], maxd[b], cnt[b] > 1 ? (last[b] - first[b]) * 1000 / (cnt[b] - 1) : 0),
		printf("        high for avg %.1f us (min %.1f max %.1f)\n", hsum[b] / cnt[b], hmin[b], hmax[b]);
	return 0;
}
