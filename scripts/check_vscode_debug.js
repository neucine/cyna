const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const { execFile, spawn } = require("node:child_process");
const fs = require("node:fs/promises");
const os = require("node:os");
const path = require("node:path");
const test = require("node:test");
const { promisify } = require("node:util");
const {
  snapshot,
  verifySources,
  verifySymbols,
  manifestPath,
  verifyBuild,
  validateBuild,
  verifyAttachedProcess,
  build,
  register,
} = require("../tools/cyna-vscode/debug");

async function temporaryProject(context) {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), "cyna debug "));
  context.after(() => fs.rm(root, { recursive: true, force: true }));
  return root;
}

test("detect dirty buffers, deleted files and same-size changes with restored timestamps", async context => {
  const root = await temporaryProject(context);
  const file = path.join(root, "helper.cy");
  await fs.writeFile(file, "const answer = 41;");
  const stat = await fs.stat(file);
  const sources = await snapshot(root);
  await verifySources(root, sources, []);
  const document = { isDirty: true, uri: { scheme: "file", fsPath: file } };
  await assert.rejects(verifySources(root, sources, [document]), /Save/);
  await fs.writeFile(file, "const answer = 42;");
  await fs.utimes(file, stat.atime, stat.mtime);
  await assert.rejects(verifySources(root, sources, []), /changed/);
  await fs.unlink(file);
  await assert.rejects(verifySources(root, sources, []), /changed/);
});

test("never reuse an old executable when the build fails or writes nothing", async context => {
  const root = await temporaryProject(context);
  await fs.writeFile(path.join(root, "old"), "unchanged");
  const token = { onCancellationRequested: () => ({ dispose() {} }) };
  const log = { appendLine() {}, append() {} };
  await assert.rejects(build(root, "/usr/bin/false", "old", token, log), /failed/);
  await assert.rejects(build(root, "/usr/bin/true", "old", token, log), /publish/);
});

test("reject missing and mismatched Apple debug symbols", { skip: process.platform !== "darwin" }, async context => {
  const root = await temporaryProject(context);
  const program = path.join(root, "app");
  const directory = `${program}.dSYM/Contents/Resources/DWARF`;
  await fs.copyFile("/bin/ls", program);
  await assert.rejects(verifySymbols(program));
  await fs.mkdir(directory, { recursive: true });
  await fs.copyFile("/bin/cat", path.join(directory, "app"));
  await assert.rejects(verifySymbols(program), /UUIDs do not match/);
});

async function digest(file) {
  return crypto.createHash("sha256").update(await fs.readFile(file)).digest("hex");
}

async function sleepingProgram(directory, name = "app") {
  const source = path.join(directory, `${name}.c`);
  const program = path.join(directory, name);
  await fs.writeFile(source, "#include <unistd.h>\nint main(void) { sleep(30); return 0; }\n");
  await promisify(execFile)("/usr/bin/cc", [source, "-o", program]);
  return program;
}

function mockVscode() {
  const provider = {};
  const factory = {};
  const warnings = [];
  const logs = [];
  const workspace = {
    isTrusted: true,
    textDocuments: [],
    onDidChangeTextDocument() { return { dispose() {} }; },
  };
  class CancellationTokenSource {
    constructor() {
      this.token = {
        isCancellationRequested: false,
        onCancellationRequested() { return { dispose() {} }; },
      };
    }
    cancel() { this.token.isCancellationRequested = true; }
    dispose() {}
  }
  const vscode = {
    workspace,
    window: {
      createOutputChannel() {
        return {
          appendLine(line) { logs.push(line); },
          append(text) { logs.push(text); },
          show() {},
        };
      },
      async withProgress(_options, task) {
        return task({ report() {} }, {
          isCancellationRequested: false,
          onCancellationRequested() { return { dispose() {} }; },
        });
      },
      showWarningMessage(message) { warnings.push(message); },
    },
    debug: {
      registerDebugConfigurationProvider(_type, value) {
        provider.value = value;
        return { dispose() {} };
      },
      registerDebugAdapterDescriptorFactory(_type, value) {
        factory.value = value;
        return { dispose() {} };
      },
      onDidTerminateDebugSession() { return { dispose() {} }; },
    },
    DebugAdapterExecutable: class {
      constructor(executable) { this.executable = executable; }
    },
    ProgressLocation: { Notification: 15 },
    CancellationTokenSource,
  };
  return { vscode, provider, factory, warnings, logs, workspace };
}

async function syntheticManifest(program, identity = "compiler-a") {
  const dwarf = path.join(`${program}.dSYM`, "Contents", "Resources", "DWARF", path.basename(program));
  const plist = path.join(`${program}.dSYM`, "Contents", "Info.plist");
  const debugId = await verifySymbols(program);
  const root = path.dirname(program);
  return {
    schema: "cyna-debug-manifest-v1",
    version: 1,
    compiler: { version: "test", identity },
    build: { profile: "debug", debug_info: true },
    paths: {
      root,
      executable: path.basename(program),
      path_remaps: [{ from: root, to: "." }],
    },
    inputs: [{
      kind: "source",
      path: path.join(root, "main.cy"),
      relative: "main.cy",
      sha256: await digest(path.join(root, "main.cy")),
    }],
    artifacts: {
      executable: { sha256: await digest(program), debug_id: debugId },
      dsym: {
        dwarf_sha256: await digest(dwarf),
        plist_sha256: await digest(plist),
        debug_id: debugId,
      },
    },
  };
}

test("validate manifest inputs, compiler identity and artifact identity", {
  skip: process.platform !== "darwin" || process.arch !== "arm64",
}, async context => {
  const root = await temporaryProject(context);
  const source = path.join(root, "main.cy");
  const program = path.join(root, "app");
  const dwarf = path.join(`${program}.dSYM`, "Contents", "Resources", "DWARF", "app");
  const plist = path.join(`${program}.dSYM`, "Contents", "Info.plist");
  await fs.writeFile(source, "const answer = 41;");
  await fs.copyFile("/bin/ls", program);
  await fs.mkdir(path.dirname(dwarf), { recursive: true });
  await fs.copyFile("/bin/ls", dwarf);
  await fs.writeFile(plist, "plist\n");
  const manifest = await syntheticManifest(program);
  await fs.writeFile(manifestPath(program), JSON.stringify(manifest));

  await verifyBuild(program, { compilerIdentity: "compiler-a", requireSymbols: true });
  await assert.rejects(
    verifyBuild(program, { compilerIdentity: "compiler-b", requireSymbols: true }),
    /compiler changed/);

  const stat = await fs.stat(source);
  await fs.writeFile(source, "const answer = 42;");
  await fs.utimes(source, stat.atime, stat.mtime);
  await assert.rejects(
    verifyBuild(program, { compilerIdentity: "compiler-a", requireSymbols: true }),
    /build input changed/);
  await fs.writeFile(source, "const answer = 41;");
  await fs.utimes(source, stat.atime, stat.mtime);

  await fs.copyFile("/bin/cp", dwarf);
  await assert.rejects(
    verifyBuild(program, { compilerIdentity: "compiler-a", requireSymbols: true }),
    /debug symbols changed/);
  await fs.copyFile("/bin/ls", dwarf);

  await fs.copyFile("/bin/cp", program);
  await assert.rejects(
    verifyBuild(program, { compilerIdentity: "compiler-a", requireSymbols: true }),
    /executable changed/);
  await fs.copyFile("/bin/ls", program);

  const { paths, ...oldFormat } = manifest;
  await fs.writeFile(manifestPath(program), JSON.stringify(oldFormat));
  await assert.rejects(
    verifyBuild(program, { compilerIdentity: "compiler-a", requireSymbols: true }),
    /does not record its source root/);

  await fs.writeFile(manifestPath(program), JSON.stringify({ ...manifest, version: 99 }));
  await assert.rejects(
    verifyBuild(program, { compilerIdentity: "compiler-a", requireSymbols: true }),
    /Unsupported Cyna debug manifest version/);

  await fs.writeFile(manifestPath(program), JSON.stringify({
    ...manifest,
    inputs: [{ ...manifest.inputs[0], relative: "../main.cy" }],
  }));
  await assert.rejects(
    verifyBuild(program, { compilerIdentity: "compiler-a", requireSymbols: true }),
    /invalid relative build input/);
});

test("resolve relocated manifests with relative inputs and source maps", async context => {
  const parent = await temporaryProject(context);
  const oldRoot = path.join(parent, "old");
  const newRoot = path.join(parent, "new");
  const source = path.join(oldRoot, "main.cy");
  const program = path.join(oldRoot, "build", "app-debug", "app");
  await fs.mkdir(path.dirname(program), { recursive: true });
  await fs.writeFile(source, "const answer = 41;");
  await fs.copyFile("/bin/ls", program);
  const manifest = {
    schema: "cyna-debug-manifest-v1",
    version: 1,
    compiler: { version: "test", identity: "compiler-a" },
    build: { profile: "debug", debug_info: true },
    paths: {
      root: oldRoot,
      executable: "build/app-debug/app",
      path_remaps: [{ from: oldRoot, to: "." }],
    },
    inputs: [{
      kind: "source",
      path: source,
      relative: "main.cy",
      sha256: await digest(source),
    }],
    artifacts: {
      executable: { sha256: await digest(program), debug_id: null },
    },
  };
  await fs.writeFile(manifestPath(program), JSON.stringify(manifest));
  await fs.rename(oldRoot, newRoot);

  const movedProgram = path.join(newRoot, "build", "app-debug", "app");
  const verified = await validateBuild(movedProgram, { compilerIdentity: "compiler-a", requireSymbols: false });
  assert.equal(verified.root, newRoot);
  assert.deepEqual(verified.sourceMap, [[oldRoot, newRoot]]);
  assert.equal(verified.inputs[0].path, path.join(newRoot, "main.cy"));
  await verifyBuild(movedProgram, { compilerIdentity: "compiler-a", requireSymbols: false });

  const deployed = path.join(parent, "deploy-app");
  await fs.copyFile(movedProgram, deployed);
  await fs.copyFile(manifestPath(movedProgram), manifestPath(deployed));
  const explicit = await validateBuild(deployed, {
    compilerIdentity: "compiler-a",
    requireSymbols: false,
    sourceRoot: newRoot,
  });
  assert.equal(explicit.root, newRoot);
  assert.deepEqual(explicit.sourceMap, [[oldRoot, newRoot]]);

  await fs.writeFile(path.join(newRoot, "main.cy"), "const answer = 42;");
  await assert.rejects(
    validateBuild(movedProgram, { compilerIdentity: "compiler-a", requireSymbols: false }),
    /build input changed/);
});

test("verify attached process identity against the selected executable", {
  skip: process.platform !== "darwin",
}, async context => {
  const root = await temporaryProject(context);
  const program = await sleepingProgram(root, "app");
  const other = await sleepingProgram(root, "other");
  const child = spawn(program);
  context.after(() => child.kill("SIGKILL"));
  await new Promise(resolve => setTimeout(resolve, 100));
  const manifest = {
    artifacts: { executable: { sha256: await digest(program) } },
  };
  const verified = await verifyAttachedProcess(program, child.pid, { manifest });
  assert.equal(verified.verified, true);
  assert.equal(await fs.realpath(verified.path), await fs.realpath(program));
  await assert.rejects(
    verifyAttachedProcess(other, child.pid, { manifest }),
    /does not match the debug manifest/);
  await assert.rejects(
    verifyAttachedProcess(other, child.pid, {}),
    /not running the selected Cyna executable/);
  const missingManifest = await verifyAttachedProcess(program, child.pid, {});
  assert.equal(missingManifest.verified, false);
  assert.match(missingManifest.reason, /no Cyna debug manifest/);
  const missingProcess = await verifyAttachedProcess(program, 99999999, { manifest });
  assert.equal(missingProcess.verified, false);
  assert.match(missingProcess.reason, /cannot read the loaded image/);
});

test("attach provider verifies relocated builds and injects the source map", {
  skip: process.platform !== "darwin" || process.arch !== "arm64",
}, async context => {
  const parent = await temporaryProject(context);
  const oldRoot = path.join(parent, "old");
  const newRoot = path.join(parent, "new");
  await fs.mkdir(oldRoot);
  const oldProgram = path.join(oldRoot, "app");
  const oldDwarf = path.join(`${oldProgram}.dSYM`, "Contents", "Resources", "DWARF", "app");
  const oldPlist = path.join(`${oldProgram}.dSYM`, "Contents", "Info.plist");
  await sleepingProgram(oldRoot, "app");
  await fs.mkdir(path.dirname(oldDwarf), { recursive: true });
  await fs.copyFile(oldProgram, oldDwarf);
  await fs.writeFile(oldPlist, "plist\n");
  const source = path.join(oldRoot, "main.cy");
  await fs.writeFile(source, "const answer = 41;");
  const debugId = await verifySymbols(oldProgram);
  const manifest = {
    schema: "cyna-debug-manifest-v1",
    version: 1,
    compiler: { version: "test", identity: "compiler-a" },
    build: { profile: "debug", debug_info: true },
    paths: { root: oldRoot, executable: "app", path_remaps: [{ from: oldRoot, to: "." }] },
    inputs: [{ kind: "source", path: source, relative: "main.cy", sha256: await digest(source) }],
    artifacts: {
      executable: { sha256: await digest(oldProgram), debug_id: debugId },
      dsym: {
        dwarf_sha256: await digest(oldDwarf),
        plist_sha256: await digest(oldPlist),
        debug_id: debugId,
      },
    },
  };
  await fs.writeFile(manifestPath(oldProgram), JSON.stringify(manifest));
  await fs.rename(oldRoot, newRoot);
  const program = path.join(newRoot, "app");
  const child = spawn(program);
  context.after(() => child.kill("SIGKILL"));
  await new Promise(resolve => setTimeout(resolve, 100));

  const mock = mockVscode();
  register(mock.vscode, { subscriptions: [] }, () => ({ command: "/usr/bin/false" }));
  const token = { isCancellationRequested: false, onCancellationRequested: () => ({ dispose() {} }) };
  const config = await mock.provider.value.resolveDebugConfigurationWithSubstitutedVariables(
    { uri: { scheme: "file", fsPath: newRoot } },
    { name: "Attach to Cyna process", type: "cyna", request: "attach", pid: child.pid, program: "app" },
    token);
  assert.equal(config.name, "Attach to Cyna process");
  assert.equal(config.program, program);
  assert.equal(config.pid, child.pid);
  assert.equal(config.cwd, newRoot);
  assert.deepEqual(config.sourceMap, [[oldRoot, newRoot]]);
  assert.deepEqual(mock.warnings, []);
  const descriptor = await mock.factory.value.createDebugAdapterDescriptor({
    id: "attach-session",
    configuration: config,
  });
  assert(descriptor instanceof mock.vscode.DebugAdapterExecutable);
});

test("attach provider labels missing identity unverified and refuses mismatches", {
  skip: process.platform !== "darwin" || process.arch !== "arm64",
}, async context => {
  const root = await temporaryProject(context);
  const program = await sleepingProgram(root, "app");
  const other = await sleepingProgram(root, "other");
  const child = spawn(program);
  context.after(() => child.kill("SIGKILL"));
  await new Promise(resolve => setTimeout(resolve, 100));
  const mock = mockVscode();
  register(mock.vscode, { subscriptions: [] }, () => ({ command: "/usr/bin/false" }));
  const token = { isCancellationRequested: false, onCancellationRequested: () => ({ dispose() {} }) };
  const folder = { uri: { scheme: "file", fsPath: root } };
  const config = await mock.provider.value.resolveDebugConfigurationWithSubstitutedVariables(
    folder,
    { name: "Attach to Cyna process", type: "cyna", request: "attach", pid: child.pid, program: "app" },
    token);
  assert.equal(config.name, "Attach to Cyna process (unverified)");
  assert.equal(config.sourceMap, undefined);
  assert.equal(mock.warnings.length, 1);
  assert.match(mock.warnings[0], /no Cyna debug manifest/);
  const descriptor = await mock.factory.value.createDebugAdapterDescriptor({
    id: "unverified-session",
    configuration: config,
  });
  assert(descriptor instanceof mock.vscode.DebugAdapterExecutable);

  await assert.rejects(
    mock.provider.value.resolveDebugConfigurationWithSubstitutedVariables(
      folder,
      { name: "Attach to Cyna process", type: "cyna", request: "attach", pid: child.pid, program: "other" },
      token),
    /not running the selected Cyna executable/);
  await assert.rejects(
    mock.provider.value.resolveDebugConfigurationWithSubstitutedVariables(
      folder,
      { name: "Attach to Cyna process", type: "cyna", request: "attach", pid: 0, program: "app" },
      token),
    /positive process ID/);
});

test("launch provider builds, verifies, and returns an adapter configuration", {
  skip: process.platform !== "darwin" || process.arch !== "arm64",
}, async context => {
  const compiler = path.resolve(__dirname, "..", "zig-out", "bin", "cyna");
  try {
    await fs.access(compiler);
  } catch {
    context.skip("Cyna compiler is not built");
    return;
  }
  const root = await temporaryProject(context);
  await fs.writeFile(path.join(root, "cyna.toml"), 'entry = "main.cy"\n[build]\nopt = "debug"\n');
  await fs.writeFile(path.join(root, "main.cy"), "fn main(): i32 { return 0; }\n");
  const program = path.join(root, "build", `${path.basename(root)}-debug`);
  const token = { isCancellationRequested: false, onCancellationRequested: () => ({ dispose() {} }) };
  const folder = { uri: { scheme: "file", fsPath: root } };
  const mock = mockVscode();
  register(mock.vscode, { subscriptions: [] }, () => ({ command: compiler }));
  const config = await mock.provider.value.resolveDebugConfigurationWithSubstitutedVariables(
    folder,
    { name: "Debug Cyna project", type: "cyna", request: "launch", args: [] },
    token);
  assert.equal(config.program, program);
  assert.equal(config.cwd, root);
  assert.equal(config.compiler, undefined);
  await fs.access(manifestPath(program));
  const descriptor = await mock.factory.value.createDebugAdapterDescriptor({
    id: "launch-session",
    configuration: config,
  });
  assert(descriptor instanceof mock.vscode.DebugAdapterExecutable);

  const dirty = mockVscode();
  dirty.workspace.textDocuments = [{
    isDirty: true,
    uri: { scheme: "file", fsPath: path.join(root, "main.cy") },
  }];
  register(dirty.vscode, { subscriptions: [] }, () => ({ command: compiler }));
  await assert.rejects(
    dirty.provider.value.resolveDebugConfigurationWithSubstitutedVariables(
      folder,
      { name: "Debug Cyna project", type: "cyna", request: "launch", args: [] },
      token),
    /Save/);
});
