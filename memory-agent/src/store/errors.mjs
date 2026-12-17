// What the store throws, and which directory-sync errors it tolerates.

export class PathEscapeError extends Error {
  constructor(msg = "path escapes the user's memory folder") {
    super(msg);
    this.name = 'PathEscapeError';
    this.code = 'PATH_ESCAPE';
  }
}

/** Memory cannot be read or written safely (unrecoverable journal, damaged forgotten.json). Fail closed. */
export class MemoryUnavailableError extends Error {
  constructor(msg) {
    super(`memory unavailable: ${msg}`);
    this.name = 'MemoryUnavailableError';
    this.code = 'MEMORY_UNAVAILABLE';
  }
}

export class UnrecoveredWriteError extends Error {
  constructor(msg) {
    super(msg);
    this.name = 'UnrecoveredWriteError';
    this.code = 'UNRECOVERED';
  }
}

// Durability: a plain fsync may not flush the device's own cache on some systems; that is accepted (docs/STORE.md).
/**
 * The only directory-sync errors that are tolerated, in one place. ENOTSUP and EOPNOTSUPP are the platform saying it does not
 * support syncing a directory. Windows cannot fsync a directory at all (opening one fails with EISDIR, EPERM or EINVAL), so
 * on the platforms listed in DIR_SYNC_UNSUPPORTED_PLATFORMS those codes are tolerated too. Any other error (EACCES, EIO, ENOSPC,
 * EINVAL on a platform that supports it, ...) fails the operation: a write or forget is never reported done without durability.
 */
export const DIR_SYNC_TOLERATED = Object.freeze(['ENOTSUP', 'EOPNOTSUPP']);
export const DIR_SYNC_UNSUPPORTED_PLATFORMS = Object.freeze({ win32: Object.freeze(['EINVAL', 'EPERM', 'EISDIR']) });
/**
 * @param {string} code
 * @param {string} [platform]
 * @returns {boolean}
 */
export function toleratedDirSyncError(code, platform = 'posix') {
  return DIR_SYNC_TOLERATED.includes(code) || (DIR_SYNC_UNSUPPORTED_PLATFORMS[platform] ?? []).includes(code);
}
