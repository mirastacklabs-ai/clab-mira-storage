// SPDX-License-Identifier: Apache-2.0
// m5-db --dir DIR --stat FILE: ten times a second, rewrite one 4 KiB row of DIR/table.dat, make it durable, and
// read another row from disk. Once a second FILE gets "ops=<n> last_ms=<ms> beat=<n>".
#include <fcntl.h>
#include <getopt.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define BLOCK 4096
#define OLD_BYTES (16 << 20) // rows that are only read; new ones go above

static double now_ms(void)
{
	struct timespec ts;

	clock_gettime(CLOCK_MONOTONIC, &ts);
	return ts.tv_sec * 1e3 + ts.tv_nsec / 1e6;
}

static void save(const char *path, unsigned long ops, double last, unsigned long beat)
{
	char tmp[4096];
	FILE *f;

	snprintf(tmp, sizeof(tmp), "%s.tmp", path);
	f = fopen(tmp, "w");
	if (!f) {
		perror(tmp);
		return;
	}
	fprintf(f, "ops=%lu last_ms=%.2f beat=%lu\n", ops, last, beat);
	if (fclose(f) || rename(tmp, path))
		perror(path);
}

int main(int argc, char **argv)
{
	static const struct option opts[] = {
		{"dir", required_argument, NULL, 'd'},
		{"stat", required_argument, NULL, 's'},
		{NULL, 0, NULL, 0},
	};
	const char *dir = NULL, *stat_path = NULL;
	char path[4096];
	void *buf;
	int c, wfd, rfd;
	off_t size, new_blocks;
	unsigned long ops = 0, beat = 0;
	double next, saved, last = 0;

	while ((c = getopt_long(argc, argv, "", opts, NULL)) != -1) {
		if (c == 'd')
			dir = optarg;
		else if (c == 's')
			stat_path = optarg;
		else
			return 2;
	}
	if (!dir || !stat_path) {
		fprintf(stderr, "usage: m5-db --dir DIR --stat FILE\n");
		return 2;
	}
	snprintf(path, sizeof(path), "%s/table.dat", dir);
	wfd = open(path, O_RDWR);
	rfd = open(path, O_RDONLY | O_DIRECT);
	if (wfd < 0 || rfd < 0) {
		perror(path);
		return 1;
	}
	size = lseek(wfd, 0, SEEK_END);
	new_blocks = (size - OLD_BYTES) / BLOCK;
	if (new_blocks < 1) {
		fprintf(stderr, "%s is too small\n", path);
		return 1;
	}
	if (posix_memalign(&buf, BLOCK, BLOCK))
		return 1;
	srandom(getpid());

	next = saved = now_ms();
	for (;;) {
		double start = now_ms(), wait;
		off_t w = OLD_BYTES + (random() % new_blocks) * BLOCK;
		off_t r = (random() % (OLD_BYTES / BLOCK)) * BLOCK;

		memset(buf, (int)(ops & 0xff), BLOCK);
		if (pwrite(wfd, buf, BLOCK, w) != BLOCK || fdatasync(wfd))
			perror("write");
		else if (pread(rfd, buf, BLOCK, r) != BLOCK)
			perror("read");
		else
			ops++;
		last = now_ms() - start;

		if (now_ms() - saved >= 1000) {
			save(stat_path, ops, last, ++beat);
			saved = now_ms();
		}
		// one operation per 100 ms; a slow one is not made up for later
		next += 100;
		wait = next - now_ms();
		if (wait > 0)
			usleep((useconds_t)(wait * 1000));
		else
			next = now_ms();
	}
}
