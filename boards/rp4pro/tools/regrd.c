/* regrd ADDR [COUNT]: print COUNT 32-bit registers from physical ADDR via /dev/mem */
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>
int main(int argc, char **argv)
{
	unsigned long a = strtoul(argv[1], 0, 0), n = argc > 2 ? strtoul(argv[2], 0, 0) : 1;
	unsigned long base = a & ~0xfffUL;
	int fd = open("/dev/mem", O_RDONLY | O_SYNC);
	volatile uint32_t *r = mmap(0, 0x2000, PROT_READ, MAP_SHARED, fd, base);
	if (r == MAP_FAILED) { perror("mmap"); return 1; }
	for (unsigned long i = 0; i < n; i++)
		printf("0x%08lx: 0x%08x\n", a + i * 4, r[(a - base) / 4 + i]);
	return 0;
}
