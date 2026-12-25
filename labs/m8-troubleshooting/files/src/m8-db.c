// SPDX-License-Identifier: Apache-2.0
// m8-db: 10 transactions a second against a data file, a write-ahead log and a text log.
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <getopt.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define REC 4096
#define RECS 256             // records per segment
#define SEG ((off_t)REC * RECS)
#define KEEP 4               // own segments kept before the oldest one is reused
#define NEW_AREA (16L << 20) // new rows go after the first 16 MiB of the data file
#define NEW_ROWS 4096
#define LINE 64
#define TICK_NS 100000000L
#define RETRY_NS 200000000L

static const char *waldir;
static unsigned long next_seq = 1, own[KEEP];
static int nown, segfd = -1, rec;

static void seg_path(char *buf, size_t len, unsigned long seq)
{
	snprintf(buf, len, "%s/wal-%08lu.seg", waldir, seq);
}

static void scan(void)
{
	DIR *d = opendir(waldir);
	struct dirent *e;
	unsigned long s;

	if (!d) {
		perror(waldir);
		exit(1);
	}
	while ((e = readdir(d)))
		if (sscanf(e->d_name, "wal-%lu.seg", &s) == 1 && s >= next_seq)
			next_seq = s + 1;
	closedir(d);
}

// Opens the next segment: a new 1 MiB file, or the oldest of its own ones once it has KEEP of them.
static int new_segment(void)
{
	char path[4096], old[4096], tmp[4096];
	int fd = -1, err;

	seg_path(path, sizeof(path), next_seq);
	if (nown == KEEP) {
		seg_path(old, sizeof(old), own[0]);
		if (rename(old, path) == 0)
			fd = open(path, O_WRONLY);
		else if (errno != ENOENT)
			return -1;
		memmove(own, own + 1, sizeof(own[0]) * (KEEP - 1));
		nown--;
	}
	if (fd < 0) {
		snprintf(tmp, sizeof(tmp), "%s/.next", waldir);
		fd = open(tmp, O_WRONLY | O_CREAT | O_TRUNC, 0600);
		if (fd < 0)
			return -1;
		if (fallocate(fd, 0, 0, SEG) != 0 || rename(tmp, path) != 0) {
			err = errno;
			close(fd);
			unlink(tmp);
			errno = err;
			return -1;
		}
	}
	own[nown++] = next_seq++;
	if (segfd >= 0)
		close(segfd);
	segfd = fd;
	rec = 0;
	return 0;
}

static int put(int fd, const char *buf, size_t len, off_t off)
{
	ssize_t n = pwrite(fd, buf, len, off);

	if (n == (ssize_t)len)
		return 0;
	if (n >= 0)
		errno = ENOSPC;
	return -1;
}

static int transaction(int data, int logfd, unsigned long id)
{
	static char page[REC];
	char line[LINE + 1];
	ssize_t n;

	if ((segfd < 0 || rec == RECS) && new_segment() != 0)
		return -1;
	memset(page, 0, sizeof(page));
	snprintf(page, sizeof(page), "txn %lu ts %lld\n", id, (long long)time(NULL));
	if (put(segfd, page, REC, (off_t)rec * REC) != 0 || fdatasync(segfd) != 0)
		return -1;
	if (put(data, page, REC, NEW_AREA + (off_t)(id % NEW_ROWS) * REC) != 0 || fdatasync(data) != 0)
		return -1;
	snprintf(line, sizeof(line), "ts=%lld txn=%lu committed%63s", (long long)time(NULL), id, "");
	line[LINE - 1] = '\n';
	n = write(logfd, line, LINE);
	if (n != LINE) {
		if (n >= 0)
			errno = ENOSPC;
		return -1;
	}
	rec++;
	return 0;
}

static void write_stat(const char *path, unsigned long commits, unsigned long enospc, unsigned long beat)
{
	char tmp[4096];
	FILE *f;

	snprintf(tmp, sizeof(tmp), "%s.tmp", path);
	f = fopen(tmp, "w");
	if (!f)
		return;
	fprintf(f, "commits=%lu enospc=%lu beat=%lu\n", commits, enospc, beat);
	if (fclose(f) == 0)
		rename(tmp, path);
}

// Reports a failure once, then at most every 10 s while it lasts.
static void complain(void)
{
	static int last;
	static time_t at;
	int err = errno;
	time_t now = time(NULL);

	if (err != last || now - at >= 10) {
		fprintf(stderr, "m8-db: transaction: %s\n", strerror(err));
		last = err;
		at = now;
	}
}

static void add_ns(struct timespec *t, long ns)
{
	t->tv_nsec += ns;
	while (t->tv_nsec >= 1000000000L) {
		t->tv_nsec -= 1000000000L;
		t->tv_sec++;
	}
}

int main(int argc, char **argv)
{
	static const struct option opts[] = {
		{"data", required_argument, NULL, 'd'},
		{"wal", required_argument, NULL, 'w'},
		{"log", required_argument, NULL, 'l'},
		{"stat", required_argument, NULL, 's'},
		{NULL, 0, NULL, 0},
	};
	const char *datadir = NULL, *log = NULL, *stat = NULL;
	unsigned long commits = 0, enospc = 0, beat = 0;
	struct timespec next, now;
	char path[4096];
	int c, data, logfd;

	while ((c = getopt_long(argc, argv, "", opts, NULL)) != -1) {
		if (c == 'd')
			datadir = optarg;
		else if (c == 'w')
			waldir = optarg;
		else if (c == 'l')
			log = optarg;
		else if (c == 's')
			stat = optarg;
		else
			return 2;
	}
	if (!datadir || !waldir || !log || !stat) {
		fprintf(stderr, "usage: m8-db --data DIR --wal DIR --log PATH --stat PATH\n");
		return 2;
	}
	snprintf(path, sizeof(path), "%s/table.dat", datadir);
	data = open(path, O_WRONLY);
	logfd = open(log, O_WRONLY | O_CREAT | O_APPEND, 0644);
	if (data < 0 || logfd < 0) {
		perror("m8-db");
		return 1;
	}
	scan();
	clock_gettime(CLOCK_MONOTONIC, &next);
	for (;;) {
		if (transaction(data, logfd, commits) == 0) {
			commits++;
			add_ns(&next, TICK_NS);
		} else {
			if (errno == ENOSPC)
				enospc++;
			complain();
			clock_gettime(CLOCK_MONOTONIC, &next);
			add_ns(&next, RETRY_NS);
		}
		write_stat(stat, commits, enospc, ++beat);
		clock_gettime(CLOCK_MONOTONIC, &now);
		if (now.tv_sec > next.tv_sec || (now.tv_sec == next.tv_sec && now.tv_nsec > next.tv_nsec))
			next = now; // late: no catch-up burst
		else
			clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &next, NULL);
	}
}
