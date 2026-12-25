// SPDX-License-Identifier: Apache-2.0
// m4-svc: appends to a log file at a steady rate.
#include <errno.h>
#include <fcntl.h>
#include <getopt.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define FILL_LINE 1024
#define TICKS_PER_S 10

static volatile sig_atomic_t reopen, quit;

static void on_signal(int sig)
{
	if (sig == SIGHUP)
		reopen = 1;
	else
		quit = 1;
}

static void usage(FILE *out)
{
	fprintf(out,
		"usage: m4-svc --log PATH --pidfile PATH [--prefill MIB] [--rate KIB_PER_S]\n"
		"  SIGHUP: reopen the log file\n"
		"  SIGTERM: exit\n");
}

// Reports a failure once, then at most every 10 s while it lasts.
static void complain(const char *what)
{
	static int last;
	static time_t at;
	int err = errno;
	time_t now = time(NULL);

	if (err != last || now - at >= 10) {
		fprintf(stderr, "m4-svc: %s: %s\n", what, strerror(err));
		last = err;
		at = now;
	}
	errno = err;
}

static int open_log(const char *path)
{
	int fd = open(path, O_WRONLY | O_CREAT | O_APPEND, 0644);

	if (fd < 0)
		complain(path);
	return fd;
}

static int write_all(int fd, const char *buf, size_t len)
{
	while (len > 0) {
		ssize_t n = write(fd, buf, len);

		if (n < 0) {
			if (errno == EINTR)
				continue;
			return -1;
		}
		buf += n;
		len -= (size_t)n;
	}
	return 0;
}

// A line of exactly len bytes: head, dots, newline.
static void make_line(char *buf, size_t len, const char *head)
{
	size_t n = strlen(head);

	memset(buf, '.', len);
	memcpy(buf, head, n < len ? n : len);
	buf[len - 1] = '\n';
}

static void prefill(int fd, long mib)
{
	static char buf[64 * FILL_LINE];
	char head[64];
	long lines = mib * 1024 * 1024 / FILL_LINE;
	long i = 0;

	while (i < lines && !quit) {
		size_t used = 0;

		while (i < lines && used < sizeof(buf)) {
			snprintf(head, sizeof(head), "filler %ld ", i++);
			make_line(buf + used, FILL_LINE, head);
			used += FILL_LINE;
		}
		if (write_all(fd, buf, used) < 0) {
			complain("write");
			return;
		}
	}
}

static int write_pid(const char *tmp)
{
	FILE *f = fopen(tmp, "w");

	if (!f)
		return -1;
	fprintf(f, "%ld\n", (long)getpid());
	return fclose(f);
}

int main(int argc, char **argv)
{
	static const struct option opts[] = {
		{"log", required_argument, NULL, 'l'},
		{"pidfile", required_argument, NULL, 'p'},
		{"prefill", required_argument, NULL, 'f'},
		{"rate", required_argument, NULL, 'r'},
		{"help", no_argument, NULL, 'h'},
		{NULL, 0, NULL, 0},
	};
	const char *log = NULL, *pidfile = NULL;
	long fill = 0, rate = 64;
	struct sigaction sa = {.sa_handler = on_signal};
	struct timespec tick = {.tv_nsec = 1000000000L / TICKS_PER_S};
	unsigned long seq = 0;
	long owed = 0;
	char head[64];
	char tmp[4096];
	char *line;
	int c, fd, written, published;

	while ((c = getopt_long(argc, argv, "", opts, NULL)) != -1) {
		switch (c) {
		case 'l':
			log = optarg;
			break;
		case 'p':
			pidfile = optarg;
			break;
		case 'f':
			fill = atol(optarg);
			break;
		case 'r':
			rate = atol(optarg);
			break;
		case 'h':
			usage(stdout);
			return 0;
		default:
			usage(stderr);
			return 2;
		}
	}
	if (!log || !pidfile || rate < 1 || rate > 10240 || fill < 0) {
		usage(stderr);
		return 2;
	}
	sigaction(SIGHUP, &sa, NULL);
	sigaction(SIGTERM, &sa, NULL);
	sigaction(SIGINT, &sa, NULL);

	line = malloc((size_t)(rate * 1024 / TICKS_PER_S) + 1);
	if (!line)
		return 1;
	fd = open_log(log);
	// a full volume is not fatal: the loop tries again
	if (fd < 0 && errno != ENOSPC)
		return 1;
	// an earlier run's files go first: the pidfile means this instance finished its prefill
	snprintf(tmp, sizeof(tmp), "%s.tmp", pidfile);
	unlink(pidfile);
	unlink(tmp);
	// written while there is room, renamed once the prefill is over: a rename needs no data block
	written = write_pid(tmp) == 0;
	if (!written)
		complain(tmp);
	if (fd >= 0)
		prefill(fd, fill);
	published = written && rename(tmp, pidfile) == 0;

	while (!quit) {
		size_t len;

		if (!published)
			published = write_pid(tmp) == 0 && rename(tmp, pidfile) == 0;
		if (reopen) {
			reopen = 0;
			if (fd >= 0)
				close(fd);
			fd = -1;
		}
		if (fd < 0)
			fd = open_log(log);
		owed += rate * 1024;
		len = (size_t)(owed / TICKS_PER_S);
		owed %= TICKS_PER_S;
		snprintf(head, sizeof(head), "ts=%lld n=%lu ", (long long)time(NULL), seq++);
		make_line(line, len, head);
		if (fd >= 0 && write_all(fd, line, len) < 0)
			complain("write");
		nanosleep(&tick, NULL);
	}
	return 0;
}
