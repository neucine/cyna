// Locate the first malformed UTF-8 sequence without changing the input.
pub extern c fn first_error(bytes: []const u8): ?Utf8Issue;
