//! Shared ownership helpers backed by reference-counted handles.

import { SyncStatus } from std.sync;

@ownership.shared
pub c struct ArcHandle {
    raw: c_ulong;
}

pub struct Arc<T> {
    handle: ArcHandle;

    pub fn init(value: T): Arc<T> {
        return arc(value);
    }

    pub fn is_valid(self: Arc<T>): bool {
        return arc_is_valid(self.handle);
    }

    pub fn with<U>(self: Arc<T>, context: U, action: fn (&T, U): void): SyncStatus {
        if not self.is_valid() {
            return SyncStatus.invalid_handle;
        }
        unchecked {
            action(&*self.ptr(), context);
        }
        return SyncStatus.ok;
    }

    pub fn with_result<U, R>(self: Arc<T>, context: U, action: fn (&T, U): R): R ! SyncStatus {
        if not self.is_valid() {
            throw SyncStatus.invalid_handle;
        }
        unchecked {
            return action(&*self.ptr(), context);
        }
    }

    pub fn raw(self: &const Arc<T>): c_ulong {
        return self.handle.raw;
    }

    pub fn from_raw(raw: c_ulong): Arc<T> {
        unchecked {
            return Arc<T> {
                handle: ArcHandle {
                    raw: raw
                }
            };
        }
    }

    pub fn borrow(self: &const Arc<T>): &const T {
        unchecked {
            return &*self.ptr();
        }
    }

    fn ptr(self: &const Arc<T>): *T {
        unchecked {
            return arc_ptr(self.handle) as~ *T;
        }
    }

}

impl ArcHandle: SharedHandle {
    type Handle = c_ulong;

    fn retain(raw: c_ulong): c_ulong {
        return arc_retain(ArcHandle {
            raw: raw
        }).raw;
    }

    fn release(raw: c_ulong): void {
        const ignored = arc_release(ArcHandle {
            raw: raw
        });
    }
}

impl<T> Arc<T>: Clone {
    fn clone(self: &const Arc<T>): Arc<T> {
        return Arc<T> {
            handle: arc_retain(self.handle)
        };
    }
}

pub fn arc<T>(value: T): Arc<T> {
    return arc_new(value);
}

@intrinsic("arc_new")
fn arc_new<T>(value: T): Arc<T>;

@abi("c")
@link.import ("cyna_std_sync_arc_new_boxed")
fn arc_new_boxed(value: *c_void, desc: *c_void): ArcHandle;

@abi("c")
@link.import ("cyna_std_sync_arc_is_valid")
fn arc_is_valid(arc: ArcHandle): bool;

@abi("c")
@link.import ("cyna_std_sync_arc_retain")
fn arc_retain(arc: ArcHandle): ArcHandle;

@abi("c")
@link.import ("cyna_std_sync_arc_release")
fn arc_release(arc: ArcHandle): SyncStatus;

@abi("c")
@link.import ("cyna_std_sync_arc_ptr")
fn arc_ptr(arc: ArcHandle): *c_void;
