#ifdef __linux__
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <sys/syscall.h>
#include <unistd.h>
#include <linux/fs.h>
#include "CLinuxUpdate.h"

#ifndef RENAME_EXCHANGE
#define RENAME_EXCHANGE (1 << 1)
#endif

/// glibc before 2.28 has no renameat2 wrapper, so the system call is made directly.
int gesto_rename_exchange(const char *first, const char *second) {
    long result = syscall(SYS_renameat2, AT_FDCWD, first, AT_FDCWD, second, RENAME_EXCHANGE);
    return result == 0 ? 0 : errno;
}
#else
#include <errno.h>
#include "CLinuxUpdate.h"

int gesto_rename_exchange(const char *first, const char *second) {
    (void)first;
    (void)second;
    return ENOSYS;
}
#endif
