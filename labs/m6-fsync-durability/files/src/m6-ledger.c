// SPDX-License-Identifier: Apache-2.0
// m6-ledger --dir DIR --acks FILE --count N --run R
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static uint32_t crc32_of(const char *p, size_t n)
{
	uint32_t c = 0xffffffffu;

	while (n--) {
		c ^= (unsigned char)*p++;
		for (int i = 0; i < 8; i++)
			c = (c >> 1) ^ (0xedb88320u & (0u - (c & 1u)));
	}
	return ~c;
}

// Append one 64-byte record to the ledger.
static int put_record(int fd, long run, long seq)
{
	char head[48], rec[128];

	snprintf(head, sizeof head, "rec run=%ld seq=%ld", run, seq);
	snprintf(rec, sizeof rec, "%s crc=%08x%64s", head, (unsigned)crc32_of(head, strlen(head)), "");
	rec[63] = '\n';
	if (write(fd, rec, 64) != 64) {
		perror("write");
		return -1;
	}
	return 0;
}

// Tell the client that the entry is saved.
static void ack(FILE *acks, long run, long seq)
{
	fprintf(acks, "ack run=%ld seq=%ld\n", run, seq);
	fflush(acks);
}

int main(int argc, char **argv)
{
	const char *dir = NULL, *ackfile = NULL;
	long count = 0, run = 0;
	char path[4096];

	for (int i = 1; i + 1 < argc; i += 2) {
		if (!strcmp(argv[i], "--dir"))
			dir = argv[i + 1];
		else if (!strcmp(argv[i], "--acks"))
			ackfile = argv[i + 1];
		else if (!strcmp(argv[i], "--count"))
			count = atol(argv[i + 1]);
		else if (!strcmp(argv[i], "--run"))
			run = atol(argv[i + 1]);
	}
	if (!dir || !ackfile || count < 1) {
		fprintf(stderr, "usage: m6-ledger --dir DIR --acks FILE --count N --run R\n");
		return 2;
	}
	snprintf(path, sizeof path, "%s/ledger.dat", dir);
	int fd = open(path, O_WRONLY | O_APPEND);
	if (fd < 0) {
		perror(path);
		return 1;
	}
	FILE *acks = fopen(ackfile, "a");
	if (!acks) {
		perror(ackfile);
		return 1;
	}
	for (long seq = 1; seq <= count; seq++) {
		if (put_record(fd, run, seq) != 0)
			return 1;
		ack(acks, run, seq);
	}
	if (ferror(acks) || fclose(acks) != 0 || close(fd) != 0) {
		perror("close");
		return 1;
	}
	return 0;
}
