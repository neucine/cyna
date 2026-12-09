const std = @import("std");
const compat = @import("../compat.zig");
const doc_comments = @import("../compiler/doc_comments.zig");
const diagnostics = @import("../compiler/diagnostics.zig");
const docgen = @import("../compiler/docgen.zig");
const loader = @import("../compiler/loader.zig");
const package = @import("../compiler/package.zig");

pub const Options = struct {
    output_path: ?[]const u8 = null,
    title: []const u8 = "Cyna API",
    include_private: bool = false,
    check: bool = false,
};

pub fn docCommand(
    allocator: std.mem.Allocator,
    input_path: ?[]const u8,
    options: Options,
    diagnostic_context: *diagnostics.Context,
) !u8 {
    const path = input_path orelse ".";
    const markdown = if (try isPackageRoot(allocator, path))
        try renderPackage(allocator, path, options, diagnostic_context)
    else
        try renderFile(allocator, path, options, diagnostic_context);
    defer allocator.free(markdown);

    if (options.check) {
        const output_path = options.output_path orelse {
            try diagnostic_context.emitPath(path, "doc --check requires --output");
            return 1;
        };
        const existing = compat.readFileAlloc(allocator, output_path, 16 * 1024 * 1024) catch |err| switch (err) {
            error.FileNotFound => {
                try diagnostic_context.emitPath(output_path, "generated API documentation is missing");
                return 1;
            },
            else => return err,
        };
        defer allocator.free(existing);
        if (!std.mem.eql(u8, existing, markdown)) {
            try diagnostic_context.emitPath(output_path, "generated API documentation is out of date; run cyna doc");
            return 1;
        }
        return 0;
    }

    if (options.output_path) |output_path| {
        try compat.writeTextFile(output_path, markdown);
    } else {
        try compat.fileWriteAll(std.Io.File.stdout(), markdown);
    }
    return 0;
}

fn isPackageRoot(allocator: std.mem.Allocator, path: []const u8) !bool {
    const manifest_path = try std.fs.path.join(allocator, &.{ path, "cyna.toml" });
    defer allocator.free(manifest_path);
    const file = compat.openFile(manifest_path, .{}) catch return false;
    compat.closeFile(file);
    return true;
}

fn renderPackage(
    allocator: std.mem.Allocator,
    package_root: []const u8,
    options: Options,
    diagnostic_context: *diagnostics.Context,
) ![]u8 {
    const modules = try package.loadPackageModulesWithDiagnostics(allocator, package_root, diagnostic_context);
    defer {
        for (modules) |module| module.deinit(allocator);
        allocator.free(modules);
    }

    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try appendPageHeader(&out, allocator, options.title);

    for (modules) |module| {
        var loaded = try loader.loadProgramWithOptions(allocator, module.path, .{
            .diagnostic_context = diagnostic_context.*,
        });
        defer loaded.deinit(allocator);
        const root = findRootModule(loaded, module.path) orelse return error.MissingRootModule;
        const section = try docgen.renderModule(
            allocator,
            loaded.program,
            module.module_name,
            loaded.module_names[root.source_index],
            loaded.sources[root.source_index],
            root.module_doc,
            .{ .include_private = options.include_private },
        );
        defer allocator.free(section);
        try out.appendSlice(allocator, section);
    }

    return finishPage(&out, allocator);
}

fn renderFile(
    allocator: std.mem.Allocator,
    path: []const u8,
    options: Options,
    diagnostic_context: *diagnostics.Context,
) ![]u8 {
    var loaded = try loader.loadProgramWithOptions(allocator, path, .{
        .diagnostic_context = diagnostic_context.*,
    });
    defer loaded.deinit(allocator);
    const canonical_path = try compat.cwdRealpathAlloc(allocator, path);
    defer allocator.free(canonical_path);
    const root = findRootModule(loaded, canonical_path) orelse return error.MissingRootModule;

    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try appendPageHeader(&out, allocator, options.title);
    const section = try docgen.renderModule(
        allocator,
        loaded.program,
        loaded.root_module_name,
        loaded.module_names[root.source_index],
        loaded.sources[root.source_index],
        root.module_doc,
        .{ .include_private = options.include_private },
    );
    defer allocator.free(section);
    try out.appendSlice(allocator, section);
    return finishPage(&out, allocator);
}

fn appendPageHeader(out: *std.ArrayListUnmanaged(u8), allocator: std.mem.Allocator, title: []const u8) !void {
    try out.print(allocator, "# {s}\n\n_Generated from Cyna source by `cyna doc`._\n\n", .{title});
}

fn finishPage(out: *std.ArrayListUnmanaged(u8), allocator: std.mem.Allocator) ![]u8 {
    while (out.items.len != 0 and out.items[out.items.len - 1] == '\n') out.items.len -= 1;
    try out.append(allocator, '\n');
    return try out.toOwnedSlice(allocator);
}

const RootModule = struct {
    source_index: usize,
    module_doc: ?doc_comments.Span,
};

fn findRootModule(loaded: loader.LoadedProgram, root_path: []const u8) ?RootModule {
    for (loaded.source_paths, 0..) |source_path, index| {
        if (!std.mem.eql(u8, source_path, root_path)) continue;
        for (loaded.program.module_infos) |info| {
            if (std.mem.eql(u8, info.source_path, root_path)) {
                return .{ .source_index = index, .module_doc = info.doc };
            }
        }
        return .{ .source_index = index, .module_doc = null };
    }
    for (loaded.module_names, 0..) |module_name, index| {
        if (!std.mem.eql(u8, module_name, loaded.root_module_name)) continue;
        for (loaded.program.module_infos) |info| {
            if (std.mem.eql(u8, info.name, loaded.root_module_name)) {
                return .{ .source_index = index, .module_doc = info.doc };
            }
        }
        return .{ .source_index = index, .module_doc = null };
    }
    return null;
}
