/* fbwatch STATEFILE SECONDS: poll DRM debugfs state, count changes of the first plane's fb id */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }
int main(int argc, char **argv)
{
	double secs = atof(argv[2]), t0 = now(); char buf[65536]; int last = -1, changes = 0, reads = 0;
	while (now() - t0 < secs) {
		FILE *f = fopen(argv[1], "r"); size_t n = fread(buf, 1, sizeof(buf) - 1, f); fclose(f); buf[n] = 0; reads++;
		char *p = strstr(buf, "fb="); if (!p) continue;
		int fb = atoi(p + 3); if (last >= 0 && fb != last) changes++; last = fb;
	}
	printf("%d fb changes in %.0f s = %.1f/s (%d reads, %.2f ms/read)\n", changes, secs, changes / secs, reads, secs * 1000 / reads);
	return 0;
}
