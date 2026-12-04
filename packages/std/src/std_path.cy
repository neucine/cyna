//! Host path string manipulation.

pub enum PathError: i32 {
    incompatible_roots = 0,
    unsupported_path,
}

pub extern c fn join(parts: []const string): string;
pub extern c fn basename(path: string): string;
pub extern c fn dirname(path: string): string;
pub extern c fn extension(path: string): ?string;
pub extern c fn stem(path: string): string;
pub extern c fn is_absolute(path: string): bool;
pub extern c fn normalize(path: string): string;
pub extern c fn relative(base: string, target: string): string ! PathError;
