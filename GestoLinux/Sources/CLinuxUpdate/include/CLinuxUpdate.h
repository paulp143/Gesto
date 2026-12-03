#ifndef C_LINUX_UPDATE_H
#define C_LINUX_UPDATE_H

/// Atomically exchanges two paths on the same filesystem (renameat2 RENAME_EXCHANGE).
/// Returns 0 or the errno value. Linux only; elsewhere returns ENOSYS.
int gesto_rename_exchange(const char *first, const char *second);

#endif
