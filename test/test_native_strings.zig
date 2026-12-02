const equality = @import("exec/equality.zig");
const io = @import("exec/io.zig");
const literals = @import("exec/literals.zig");
const slices = @import("exec/slices.zig");
const strings = @import("exec/strings.zig");
const slice = @import("exec/slice.zig");
const binary = @import("exec/binary.zig");

test {
    _ = equality;
    _ = io;
    _ = literals;
    _ = slices;
    _ = strings;
    _ = slice;
    _ = binary;
}
