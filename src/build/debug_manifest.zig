const std = @import("std");
const build_options = @import("build_options");
const compat = @import("../compat.zig");
const diagnostics = @import("../compiler/diagnostics.zig");
const build_model = @import("model.zig");
const cache_bundle = @import("cache_bundle.zig");

pub const schema = "cyna-debug-manifest-v1";
pub const schema_version: u32 = 1;
pub const suffix = ".cyna-debug.json";

const Input = struct {
    kind: []const u8,
    path: []const u8,
    sha256: [64]u8,
};

pub const InputFile = struct {
    kind: []const u8,
    path: []const u8,
};

pub const Snapshot = struct {
    arena: std.heap.ArenaAllocator,
    root: []const u8,
    inputs: []Input,
    inputs_complete: bool,

    pub fn capture(
        allocator: std.mem.Allocator,
        target: build_model.BuildTarget,
        source_paths: []const []const u8,
        source_bytes: []const []const u8,
        extra_inputs: []const InputFile,
        inputs_complete: bool,
    ) !Snapshot {
        if (source_paths.len != source_bytes.len) return error.InvalidSourceSet;
        var arena_state = std.heap.ArenaAllocator.init(allocator);
        errdefer arena_state.deinit();
        const arena = arena_state.allocator();
        const root = try compat.cwdRealpathAlloc(arena, target.root_dir);

        var list: std.ArrayListUnmanaged(Input) = .empty;
        var seen: std.StringHashMapUnmanaged(void) = .empty;
        for (source_paths, source_bytes) |path, bytes| {
            const canonical = try compat.cwdRealpathAlloc(arena, path);
            if (seen.contains(canonical)) continue;
            try seen.put(arena, canonical, {});
            try list.append(arena, .{
                .kind = "source",
                .path = canonical,
                .sha256 = hashBytesHex(bytes),
            });
        }

        if (target.manifest_path) |path| {
            try addFileIfExists(arena, &list, &seen, "project-manifest", path);
        }
        const root_lock = try std.fs.path.join(arena, &.{ target.root_dir, "cyna.lock" });
        try addFileIfExists(arena, &list, &seen, "lockfile", root_lock);
        for (source_paths) |path| {
            try addNearestPackageMetadata(arena, &list, &seen, path);
        }
        for (target.c_sources.sources) |path| {
            try addFile(arena, &list, &seen, "c-source", path);
        }
        for (target.dependency_c_sources) |group| {
            for (group.sources) |path| {
                try addFile(arena, &list, &seen, "dependency-c-source", path);
            }
        }
        for (target.asm_sources.sources) |path| {
            try addFile(arena, &list, &seen, "asm-source", path);
        }
        if (target.link.script) |path| {
            try addFile(arena, &list, &seen, "link-script", path);
        }
        for (extra_inputs) |input| {
            try addFile(arena, &list, &seen, input.kind, input.path);
        }

        return .{
            .arena = arena_state,
            .root = root,
            .inputs = try list.toOwnedSlice(arena),
            .inputs_complete = inputs_complete,
        };
    }

    pub fn deinit(self: *Snapshot) void {
        self.arena.deinit();
        self.* = undefined;
    }

    pub fn publish(
        self: *Snapshot,
        allocator: std.mem.Allocator,
        target: build_model.BuildTarget,
        output_path: []const u8,
        toolchain_identity: ?[]const u8,
        diagnostic_context: *diagnostics.Context,
    ) !void {
        if (target.output_kind != .exe or !target.debugInfoEnabled()) return;
        const arena = self.arena.allocator();
        if (!self.inputs_complete) {
            try diagnostic_context.emitPath(target.source_path, "could not record all native header dependencies for the debug manifest");
            return error.DebugManifestIncomplete;
        }

        for (self.inputs) |input| {
            const current = hashFileHex(allocator, input.path) catch |err| switch (err) {
                error.FileNotFound, error.AccessDenied => {
                    try diagnostic_context.emitPath(input.path, "build input disappeared during compilation; rebuild before debugging");
                    return error.BuildInputChanged;
                },
                else => return err,
            };
            if (!std.mem.eql(u8, &current, &input.sha256)) {
                try diagnostic_context.emitPath(input.path, "build input changed during compilation; rebuild before debugging");
                return error.BuildInputChanged;
            }
        }

        const absolute_output = try compat.cwdRealpathAlloc(arena, output_path);
        const output_sha256 = try hashFileHex(allocator, absolute_output);
        const output_debug_id = try machODebugId(allocator, absolute_output);

        const dsym = if (target.needsDsym()) blk: {
            const dwarf_path = try build_model.DsymPart.dwarf.path(arena, absolute_output, null);
            const plist_path = try build_model.DsymPart.plist.path(arena, absolute_output, null);
            const dwarf_sha256 = hashFileHex(allocator, dwarf_path) catch |err| {
                try diagnostic_context.emitPath(dwarf_path, "debug symbols are missing after the build");
                return err;
            };
            const plist_sha256 = hashFileHex(allocator, plist_path) catch |err| {
                try diagnostic_context.emitPath(plist_path, "debug symbol metadata is missing after the build");
                return err;
            };
            const dwarf_debug_id = try machODebugId(allocator, dwarf_path);
            if (!sameOptionalText(output_debug_id, dwarf_debug_id)) {
                try diagnostic_context.emitPath(absolute_output, "executable and debug symbols have different identities");
                return error.DebugMetadataMismatch;
            }
            break :blk DsymArtifact{
                .dwarf_sha256 = dwarf_sha256,
                .plist_sha256 = plist_sha256,
                .debug_id = output_debug_id,
            };
        } else null;

        var out: std.ArrayListUnmanaged(u8) = .empty;
        try render(
            arena,
            &out,
            target,
            self.root,
            absolute_output,
            self.inputs,
            output_sha256,
            output_debug_id,
            dsym,
            toolchain_identity,
        );
        const manifest_path = try pathFor(arena, output_path);
        try cache_bundle.writeAtomic(manifest_path, out.items, 0o644);
    }
};

const DsymArtifact = struct {
    dwarf_sha256: [64]u8,
    plist_sha256: [64]u8,
    debug_id: ?[36]u8,
};

pub fn pathFor(allocator: std.mem.Allocator, output_path: []const u8) ![]u8 {
    return std.fmt.allocPrint(allocator, "{s}{s}", .{ output_path, suffix });
}

pub fn hashBytesHex(bytes: []const u8) [64]u8 {
    var digest: [std.crypto.hash.sha2.Sha256.digest_length]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(bytes, &digest, .{});
    return std.fmt.bytesToHex(digest, .lower);
}

fn hashFileHex(allocator: std.mem.Allocator, path: []const u8) ![64]u8 {
    const bytes = try compat.readFileAlloc(allocator, path, 512 * 1024 * 1024);
    defer allocator.free(bytes);
    return hashBytesHex(bytes);
}

fn addFileIfExists(
    allocator: std.mem.Allocator,
    list: *std.ArrayListUnmanaged(Input),
    seen: *std.StringHashMapUnmanaged(void),
    kind: []const u8,
    path: []const u8,
) !void {
    if (!pathExists(path)) return;
    try addFile(allocator, list, seen, kind, path);
}

fn addFile(
    allocator: std.mem.Allocator,
    list: *std.ArrayListUnmanaged(Input),
    seen: *std.StringHashMapUnmanaged(void),
    kind: []const u8,
    path: []const u8,
) !void {
    const canonical = try compat.cwdRealpathAlloc(allocator, path);
    if (seen.contains(canonical)) return;
    try seen.put(allocator, canonical, {});
    try list.append(allocator, .{
        .kind = kind,
        .path = canonical,
        .sha256 = try hashFileHex(allocator, canonical),
    });
}

fn addNearestPackageMetadata(
    allocator: std.mem.Allocator,
    list: *std.ArrayListUnmanaged(Input),
    seen: *std.StringHashMapUnmanaged(void),
    source_path: []const u8,
) !void {
    var directory = std.fs.path.dirname(source_path);
    while (directory) |dir| {
        const local_manifest = try std.fs.path.join(allocator, &.{ dir, "cyna.toml" });
        if (pathExists(local_manifest)) {
            try addFile(allocator, list, seen, "package-manifest", local_manifest);
            const lockfile = try std.fs.path.join(allocator, &.{ dir, "cyna.lock" });
            try addFileIfExists(allocator, list, seen, "lockfile", lockfile);
            return;
        }
        const installed_manifest = try std.fs.path.join(allocator, &.{ dir, "manifest.toml" });
        if (pathExists(installed_manifest)) {
            try addFile(allocator, list, seen, "package-manifest", installed_manifest);
            const lockfile = try std.fs.path.join(allocator, &.{ dir, "cyna.lock" });
            try addFileIfExists(allocator, list, seen, "lockfile", lockfile);
            return;
        }
        const parent = std.fs.path.dirname(dir) orelse return;
        if (std.mem.eql(u8, parent, dir)) return;
        directory = parent;
    }
}

fn pathExists(path: []const u8) bool {
    compat.access(path, .{}) catch return false;
    return true;
}

fn relativeToRoot(allocator: std.mem.Allocator, root: []const u8, absolute: []const u8) !?[]const u8 {
    if (root.len == 0 or absolute.len <= root.len) return null;
    const separator = std.fs.path.sep;
    if (root.len == 1 and root[0] == separator) {
        if (absolute[0] != separator) return null;
        return try allocator.dupe(u8, absolute[1..]);
    }
    if (!std.mem.startsWith(u8, absolute, root)) return null;
    if (absolute[root.len] != separator) return null;
    return try allocator.dupe(u8, absolute[root.len + 1 ..]);
}

fn render(
    allocator: std.mem.Allocator,
    out: *std.ArrayListUnmanaged(u8),
    target: build_model.BuildTarget,
    root: []const u8,
    absolute_output: []const u8,
    inputs: []const Input,
    output_sha256: [64]u8,
    output_debug_id: ?[36]u8,
    dsym: ?DsymArtifact,
    toolchain_identity: ?[]const u8,
) !void {
    try out.appendSlice(allocator, "{\n");
    try out.appendSlice(allocator, "  \"schema\": ");
    try appendJsonString(out, allocator, schema);
    try out.appendSlice(allocator, ",\n  \"version\": 1,\n");
    try out.appendSlice(allocator, "  \"compiler\": {\"version\": ");
    try appendJsonString(out, allocator, build_options.cyna_version);
    try out.appendSlice(allocator, ", \"identity\": ");
    try appendJsonString(out, allocator, target.compiler_identity);
    try out.appendSlice(allocator, "},\n");

    try out.appendSlice(allocator, "  \"build\": {");
    try appendKeyString(out, allocator, "target", effectiveTargetName(target));
    try out.appendSlice(allocator, ", ");
    try appendKeyString(out, allocator, "requested_target", target.target orelse "native");
    try out.appendSlice(allocator, ", ");
    try appendKeyOptionalString(out, allocator, "cpu", target.cpu);
    try out.appendSlice(allocator, ", ");
    try appendKeyStringSlice(out, allocator, "features", target.features);
    try out.appendSlice(allocator, ", ");
    try appendKeyString(out, allocator, "output_kind", @tagName(target.output_kind));
    try out.appendSlice(allocator, ", ");
    try appendKeyString(out, allocator, "profile", @tagName(target.opt));
    try out.appendSlice(allocator, ", ");
    try appendKeyBool(out, allocator, "debug_info", target.debugInfoEnabled());
    try out.appendSlice(allocator, ", ");
    try appendKeyBool(out, allocator, "lto", target.lto);
    try out.appendSlice(allocator, ", ");
    try appendKeyBool(out, allocator, "single_module", target.single_module);
    try out.appendSlice(allocator, ", ");
    try appendKeyString(out, allocator, "cross_module", @tagName(target.cross_module));
    try out.appendSlice(allocator, ", ");
    try appendKeyBool(out, allocator, "vectorize", target.vectorize);
    try out.appendSlice(allocator, ", ");
    try appendKeyBool(out, allocator, "leak_check", target.leak_check);
    try out.appendSlice(allocator, ", ");
    try appendKeyString(out, allocator, "root_dir", target.root_dir);
    try out.appendSlice(allocator, ", ");
    try appendKeyString(out, allocator, "source_path", target.source_path);
    try out.appendSlice(allocator, ", \"toolchain\": {");
    const bundle = toolchainBundleFor(target);
    try appendKeyString(out, allocator, "bundle", if (bundle) |value| value.id else "unknown");
    try out.appendSlice(allocator, ", ");
    try appendKeyString(out, allocator, "version", if (bundle) |value| value.version else "unknown");
    try out.appendSlice(allocator, ", ");
    try appendKeyOptionalString(out, allocator, "identity", toolchain_identity);
    try out.appendSlice(allocator, "}, \"link\": {");
    try appendKeyStringSlice(out, allocator, "libs", target.link.libs);
    try out.appendSlice(allocator, ", ");
    try appendKeyStringSlice(out, allocator, "search_paths", target.link.search_paths);
    try out.appendSlice(allocator, ", ");
    try appendKeyOptionalString(out, allocator, "entry_symbol", target.link.entry_symbol);
    try out.appendSlice(allocator, ", ");
    try appendKeyOptionalString(out, allocator, "script", target.link.script);
    try out.appendSlice(allocator, "}},\n");

    try out.appendSlice(allocator, "  \"paths\": {\"root\": ");
    try appendJsonString(out, allocator, root);
    try out.appendSlice(allocator, ", \"executable\": ");
    if (try relativeToRoot(allocator, root, absolute_output)) |relative| {
        try appendJsonString(out, allocator, relative);
    } else {
        try appendJsonString(out, allocator, absolute_output);
    }
    try out.appendSlice(allocator, ", \"path_remaps\": [{\"from\": ");
    try appendJsonString(out, allocator, root);
    try out.appendSlice(allocator, ", \"to\": \".\"}]},\n");

    try out.appendSlice(allocator, "  \"inputs\": [");
    for (inputs, 0..) |input, index| {
        if (index != 0) try out.appendSlice(allocator, ",");
        try out.appendSlice(allocator, "\n    {\"kind\": ");
        try appendJsonString(out, allocator, input.kind);
        try out.appendSlice(allocator, ", \"path\": ");
        try appendJsonString(out, allocator, input.path);
        try out.appendSlice(allocator, ", \"sha256\": ");
        try appendJsonString(out, allocator, &input.sha256);
        try out.appendSlice(allocator, ", \"relative\": ");
        if (try relativeToRoot(allocator, root, input.path)) |relative| {
            try appendJsonString(out, allocator, relative);
        } else {
            try out.appendSlice(allocator, "null");
        }
        try out.appendSlice(allocator, "}");
    }
    if (inputs.len != 0) try out.appendSlice(allocator, "\n  ");
    try out.appendSlice(allocator, "],\n");

    try out.appendSlice(allocator, "  \"artifacts\": {\n");
    try out.appendSlice(allocator, "    \"executable\": {\"sha256\": ");
    try appendJsonString(out, allocator, &output_sha256);
    try out.appendSlice(allocator, ", \"debug_id\": ");
    if (output_debug_id) |value| {
        try appendJsonString(out, allocator, &value);
    } else {
        try out.appendSlice(allocator, "null");
    }
    try out.appendSlice(allocator, "}");
    if (dsym) |symbols| {
        try out.appendSlice(allocator, ",\n    \"dsym\": {\"dwarf_sha256\": ");
        try appendJsonString(out, allocator, &symbols.dwarf_sha256);
        try out.appendSlice(allocator, ", \"plist_sha256\": ");
        try appendJsonString(out, allocator, &symbols.plist_sha256);
        try out.appendSlice(allocator, ", \"debug_id\": ");
        if (symbols.debug_id) |value| {
            try appendJsonString(out, allocator, &value);
        } else {
            try out.appendSlice(allocator, "null");
        }
        try out.appendSlice(allocator, "}");
    }
    try out.appendSlice(allocator, "\n  }\n}\n");
}

fn effectiveTargetName(target: build_model.BuildTarget) []const u8 {
    const supported = build_model.supportedTarget(target.target) catch null;
    return if (supported) |value| value.target_support.id else target.target orelse "native";
}

fn toolchainBundleFor(target: build_model.BuildTarget) ?build_model.ToolchainBundleSpec {
    const supported = (build_model.supportedTarget(target.target) catch null) orelse return null;
    for (build_model.toolchain_bundles) |bundle| {
        if (std.mem.eql(u8, bundle.id, supported.llvm_tool_bundle)) return bundle;
    }
    return null;
}

fn appendKeyString(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    key: []const u8,
    value: []const u8,
) !void {
    try out.append(allocator, '"');
    try out.appendSlice(allocator, key);
    try out.appendSlice(allocator, "\": ");
    try appendJsonString(out, allocator, value);
}

fn appendKeyOptionalString(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    key: []const u8,
    value: ?[]const u8,
) !void {
    try out.append(allocator, '"');
    try out.appendSlice(allocator, key);
    try out.appendSlice(allocator, "\": ");
    try appendJsonOptionalString(out, allocator, value);
}

fn appendKeyStringSlice(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    key: []const u8,
    values: []const []const u8,
) !void {
    try out.append(allocator, '"');
    try out.appendSlice(allocator, key);
    try out.appendSlice(allocator, "\": [");
    for (values, 0..) |value, index| {
        if (index != 0) try out.appendSlice(allocator, ", ");
        try appendJsonString(out, allocator, value);
    }
    try out.append(allocator, ']');
}

fn appendKeyBool(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    key: []const u8,
    value: bool,
) !void {
    try out.append(allocator, '"');
    try out.appendSlice(allocator, key);
    try out.appendSlice(allocator, if (value) "\": true" else "\": false");
}

fn appendJsonOptionalString(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    value: ?[]const u8,
) !void {
    if (value) |text| return appendJsonString(out, allocator, text);
    try out.appendSlice(allocator, "null");
}

fn appendJsonString(
    out: *std.ArrayListUnmanaged(u8),
    allocator: std.mem.Allocator,
    value: []const u8,
) !void {
    const hex = "0123456789abcdef";
    try out.append(allocator, '"');
    for (value) |byte| {
        switch (byte) {
            '"' => try out.appendSlice(allocator, "\\\""),
            '\\' => try out.appendSlice(allocator, "\\\\"),
            '\n' => try out.appendSlice(allocator, "\\n"),
            '\r' => try out.appendSlice(allocator, "\\r"),
            '\t' => try out.appendSlice(allocator, "\\t"),
            0x08 => try out.appendSlice(allocator, "\\b"),
            0x0c => try out.appendSlice(allocator, "\\f"),
            0...0x07, 0x0b, 0x0e...0x1f => {
                try out.appendSlice(allocator, "\\u00");
                try out.append(allocator, hex[byte >> 4]);
                try out.append(allocator, hex[byte & 0x0f]);
            },
            else => try out.append(allocator, byte),
        }
    }
    try out.append(allocator, '"');
}

fn machODebugId(allocator: std.mem.Allocator, path: []const u8) !?[36]u8 {
    const bytes = try compat.readFileAlloc(allocator, path, 512 * 1024 * 1024);
    defer allocator.free(bytes);
    if (bytes.len < 28) return null;

    const magic = std.mem.readInt(u32, bytes[0..4], .little);
    const is_64 = magic == 0xfeedfacf;
    const is_32 = magic == 0xfeedface;
    if (!is_64 and !is_32) return null;
    const header_size: usize = if (is_64) 32 else 28;
    if (bytes.len < header_size) return null;

    const command_count = std.mem.readInt(u32, bytes[16..20], .little);
    var offset = header_size;
    var index: usize = 0;
    while (index < command_count) : (index += 1) {
        if (offset + 8 > bytes.len) return null;
        const command = std.mem.readInt(u32, bytes[offset..][0..4], .little);
        const command_size = std.mem.readInt(u32, bytes[offset + 4 ..][0..4], .little);
        if (command_size < 8 or offset + command_size > bytes.len) return null;
        if (command == 0x1b and command_size >= 24) {
            const uuid: *const [16]u8 = bytes[offset + 8 ..][0..16];
            return formatUuid(uuid.*);
        }
        offset += command_size;
    }
    return null;
}

fn formatUuid(bytes: [16]u8) [36]u8 {
    const hex = "0123456789abcdef";
    var out: [36]u8 = undefined;
    var out_index: usize = 0;
    for (bytes, 0..) |byte, index| {
        if (index == 4 or index == 6 or index == 8 or index == 10) {
            out[out_index] = '-';
            out_index += 1;
        }
        out[out_index] = hex[byte >> 4];
        out[out_index + 1] = hex[byte & 0x0f];
        out_index += 2;
    }
    return out;
}

fn sameOptionalText(a: ?[36]u8, b: ?[36]u8) bool {
    if (a == null or b == null) return a == null and b == null;
    return std.mem.eql(u8, &a.?, &b.?);
}

test "debug manifest records frozen inputs and artifact identity" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    const allocator = std.testing.allocator;
    const root = try compat.tmpDirRealpathAlloc(allocator, &tmp, ".");
    defer allocator.free(root);

    const source = try std.fs.path.join(allocator, &.{ root, "main.cy" });
    defer allocator.free(source);
    const manifest = try std.fs.path.join(allocator, &.{ root, "cyna.toml" });
    defer allocator.free(manifest);
    const output = try std.fs.path.join(allocator, &.{ root, "app" });
    defer allocator.free(output);
    try compat.writeTextFile(source, "fn main(): i32 { return 42; }\n");
    try compat.writeTextFile(manifest, "entry = \"main.cy\"\n");

    var fake_macho: [64]u8 = @splat(0);
    std.mem.writeInt(u32, fake_macho[0..4], 0xfeedfacf, .little);
    std.mem.writeInt(u32, fake_macho[16..20], 1, .little);
    std.mem.writeInt(u32, fake_macho[32..36], 0x1b, .little);
    std.mem.writeInt(u32, fake_macho[36..40], 24, .little);
    @memcpy(fake_macho[40..56], &[_]u8{
        0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77,
        0x88, 0x99, 0xaa, 0xbb, 0xcc, 0xdd, 0xee, 0xff,
    });
    try compat.writeTextFile(output, &fake_macho);

    var target = build_model.BuildTarget{
        .is_project = true,
        .display_path = try allocator.dupe(u8, manifest),
        .root_dir = try allocator.dupe(u8, root),
        .source_path = try allocator.dupe(u8, source),
        .name = try allocator.dupe(u8, "app"),
        .manifest_path = try allocator.dupe(u8, manifest),
        .debug_info = true,
    };
    defer target.deinit(allocator);

    if (target.needsDsym()) {
        const dwarf = try build_model.DsymPart.dwarf.path(allocator, output, null);
        defer allocator.free(dwarf);
        const plist = try build_model.DsymPart.plist.path(allocator, output, null);
        defer allocator.free(plist);
        try compat.makePath(std.fs.path.dirname(dwarf).?);
        try compat.makePath(std.fs.path.dirname(plist).?);
        try compat.writeTextFile(dwarf, &fake_macho);
        try compat.writeTextFile(plist, "plist\n");
    }

    const bytes = try compat.readFileAlloc(allocator, source, 1024);
    defer allocator.free(bytes);
    var snapshot = try Snapshot.capture(allocator, target, &.{source}, &.{bytes}, &.{}, true);
    defer snapshot.deinit();
    var diagnostic_context = diagnostics.Context.discarded();
    try snapshot.publish(allocator, target, output, "toolchain-id", &diagnostic_context);

    const manifest_path = try pathFor(allocator, output);
    defer allocator.free(manifest_path);
    const rendered = try compat.readFileAlloc(allocator, manifest_path, 1024 * 1024);
    defer allocator.free(rendered);
    try std.testing.expect(std.mem.indexOf(u8, rendered, "\"schema\": \"cyna-debug-manifest-v1\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, rendered, "\"version\": 1") != null);
    try std.testing.expect(std.mem.indexOf(u8, rendered, "\"relative\": \"main.cy\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, rendered, "\"executable\": \"app\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, rendered, "\"path_remaps\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, rendered, "\"debug_id\": \"00112233-4455-6677-8899-aabbccddeeff\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, rendered, "\"toolchain\"") != null);

    try compat.writeTextFile(source, "fn main(): i32 { return 43; }\n");
    try std.testing.expectError(error.BuildInputChanged, snapshot.publish(allocator, target, output, "toolchain-id", &diagnostic_context));
}
