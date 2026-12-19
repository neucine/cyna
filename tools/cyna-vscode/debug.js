const cp = require("child_process");
const crypto = require("crypto");
const fs = require("fs").promises;
const path = require("path");
const execFile = require("util").promisify(cp.execFile);

async function fingerprint(file) {
  return crypto.createHash("sha256").update(await fs.readFile(file)).digest("hex");
}

async function snapshot(root) {
  const sources = new Map();
  async function visit(directory) {
    for (const entry of await fs.readdir(directory, { withFileTypes: true })) {
      const file = path.join(directory, entry.name);
      if (entry.isDirectory()) {
        if (![".git", ".cyna-cache", ".zig-cache", "zig-out", "node_modules", "build"].includes(entry.name)) {
          await visit(file);
        }
      } else if (entry.name.endsWith(".cy") || ["cyna.toml", "cyna.lock"].includes(entry.name)) {
        sources.set(file, await fingerprint(file));
      }
    }
  }
  await visit(root);
  return sources;
}

function checkBuffers(root, sources, documents) {
  for (const document of documents) {
    if (!document.isDirty || document.uri.scheme !== "file") continue;
    const file = document.uri.fsPath;
    if (sources.has(file) || (file.startsWith(root + path.sep) && file.endsWith(".cy"))) {
      throw new Error(`Save ${file} before debugging.`);
    }
  }
}

async function verifySources(root, before, documents) {
  const after = await snapshot(root);
  for (const file of before.keys()) {
    if (!file.startsWith(root + path.sep)) after.set(file, await fingerprint(file));
  }
  for (const file of new Set([...before.keys(), ...after.keys()])) {
    if (before.get(file) !== after.get(file)) {
      throw new Error(`${file} changed during the build. Start debugging again.`);
    }
  }
  checkBuffers(root, before, documents);
}

async function verifySymbols(program) {
  const dwarf = path.join(`${program}.dSYM`, "Contents", "Resources", "DWARF", path.basename(program));
  const { stdout } = await execFile("/usr/bin/dwarfdump", ["--uuid", program, dwarf]).catch(error => {
    throw new Error(`Cannot read Cyna debug symbols. Use a native debug build and a compiler with dSYM support. ${error.message}`);
  });
  const byArchitecture = new Map();
  for (const match of stdout.matchAll(/^UUID: ([\da-f-]+) \(([^)]+)\)/gim)) {
    const architecture = match[2].toLowerCase();
    const ids = byArchitecture.get(architecture) || [];
    ids.push(match[1]);
    byArchitecture.set(architecture, ids);
  }
  const groups = [...byArchitecture.values()];
  if (groups.length === 0 || groups.some(ids => ids.length !== 2 || ids[0] !== ids[1])) {
    throw new Error("Cyna executable and dSYM UUIDs do not match. Rebuild before debugging.");
  }
  return groups[0][0];
}

function manifestPath(program) {
  return `${program}.cyna-debug.json`;
}

async function compilerIdentity(compiler) {
  const result = await execFile(compiler, ["version", "--verbose"]).catch(error => {
    throw new Error(`Cannot identify the selected Cyna compiler. ${error.message}`);
  });
  const output = `${result.stdout || ""}\n${result.stderr || ""}`;
  const match = /^compiler-build: ([\da-f]+)\s*$/m.exec(output);
  if (!match) throw new Error("The selected Cyna compiler does not report a build identity. Use the current compiler and rebuild.");
  return match[1];
}

const manifestSchema = "cyna-debug-manifest-v1";
const manifestVersion = 1;

function normalizedId(value) {
  return typeof value === "string" ? value.toLowerCase() : "";
}

function validRelativePath(relative) {
  if (typeof relative !== "string" || !relative || path.isAbsolute(relative)) return false;
  return relative.split(/[\\/]/).every(part => part.length > 0 && part !== "." && part !== "..");
}

async function pathExists(file) {
  try {
    await fs.access(file);
    return true;
  } catch {
    return false;
  }
}

async function resolveSourceRoot(manifest, program, options = {}) {
  if (options.sourceRoot) return path.resolve(options.sourceRoot);
  const recorded = typeof manifest.paths?.root === "string" && manifest.paths.root ? manifest.paths.root : null;
  if (recorded && await pathExists(recorded)) return recorded;
  const executable = typeof manifest.paths?.executable === "string" && manifest.paths.executable ? manifest.paths.executable : null;
  if (executable && !path.isAbsolute(executable)) {
    const relative = executable.split(/[\\/]/).join(path.sep);
    const programPath = path.resolve(program);
    const suffix = path.sep + relative;
    if (programPath.endsWith(suffix)) {
      const derived = programPath.slice(0, -suffix.length);
      return derived || path.sep;
    }
  }
  return recorded;
}

function resolveInputPath(input, root) {
  if (root && validRelativePath(input.relative)) {
    return path.join(root, input.relative.split(/[\\/]/).join(path.sep));
  }
  return input.path;
}

function sourceMapFor(manifest, root) {
  const recorded = typeof manifest.paths?.root === "string" && manifest.paths.root ? manifest.paths.root : null;
  if (recorded && root && recorded !== root) return [[recorded, root]];
  return [];
}

async function validateBuild(program, options = {}) {
  const file = manifestPath(program);
  let manifest;
  try {
    manifest = JSON.parse(await fs.readFile(file, "utf8"));
  } catch (error) {
    if (options.allowMissing && error.code === "ENOENT") return null;
    throw new Error(`Missing or invalid Cyna debug manifest at ${file}. Rebuild with the current compiler. ${error.message}`);
  }
  if (!manifest || manifest.schema !== manifestSchema || manifest.version !== manifestVersion) {
    throw new Error("Unsupported Cyna debug manifest version. Rebuild with the current compiler.");
  }
  if (options.compilerIdentity && manifest.compiler?.identity !== options.compilerIdentity) {
    throw new Error("Cyna compiler changed after the build. Rebuild before debugging.");
  }
  if (!manifest.paths || typeof manifest.paths.root !== "string" || manifest.paths.root.length === 0) {
    throw new Error("Cyna debug manifest does not record its source root. Rebuild before debugging.");
  }

  const executable = manifest.artifacts?.executable;
  if (!executable || typeof executable.sha256 !== "string") {
    throw new Error("Cyna debug manifest does not describe the executable. Rebuild before debugging.");
  }
  if (await fingerprint(program) !== executable.sha256) {
    throw new Error("Cyna executable changed after the build. Rebuild before debugging.");
  }

  const requireSymbols = options.requireSymbols ?? (process.platform === "darwin");
  const dsym = manifest.artifacts.dsym;
  if (dsym || requireSymbols) {
    if (!dsym) {
      throw new Error("Cyna debug manifest does not describe the debug symbols. Rebuild before debugging.");
    }
    const dwarf = path.join(`${program}.dSYM`, "Contents", "Resources", "DWARF", path.basename(program));
    const plist = path.join(`${program}.dSYM`, "Contents", "Info.plist");
    const [dwarfHash, plistHash] = await Promise.all([
      fingerprint(dwarf).catch(error => { throw new Error(`Cyna debug symbols are missing. Rebuild before debugging. ${error.message}`); }),
      fingerprint(plist).catch(error => { throw new Error(`Cyna debug symbol metadata is missing. Rebuild before debugging. ${error.message}`); }),
    ]);
    if (dsym.dwarf_sha256 !== dwarfHash || dsym.plist_sha256 !== plistHash) {
      throw new Error("Cyna debug symbols changed after the build. Rebuild before debugging.");
    }
    let symbolId;
    try {
      symbolId = await verifySymbols(program);
    } catch (error) {
      throw new Error(`Cannot verify Cyna debug symbols. Rebuild before debugging. ${error.message}`);
    }
    const expectedId = normalizedId(symbolId);
    if (normalizedId(executable.debug_id) !== expectedId || normalizedId(dsym.debug_id) !== expectedId) {
      throw new Error("Cyna executable and dSYM identities do not match the debug manifest. Rebuild before debugging.");
    }
  }

  if (!Array.isArray(manifest.inputs)) {
    throw new Error("Cyna debug manifest does not list build inputs. Rebuild before debugging.");
  }
  const root = await resolveSourceRoot(manifest, program, options);
  if (!root) {
    throw new Error("Cannot locate the Cyna source root for this debug manifest. Set sourceRoot to the current project root.");
  }
  const inputs = [];
  for (const input of manifest.inputs) {
    if (!input || typeof input.path !== "string" || !input.path || typeof input.sha256 !== "string") {
      throw new Error("Cyna debug manifest contains an invalid build input. Rebuild before debugging.");
    }
    if (input.relative !== undefined && input.relative !== null && !validRelativePath(input.relative)) {
      throw new Error("Cyna debug manifest contains an invalid relative build input. Rebuild before debugging.");
    }
    const resolved = resolveInputPath(input, root);
    let current;
    try {
      current = await fingerprint(resolved);
    } catch (error) {
      throw new Error(`Cyna build input is missing: ${resolved}. Rebuild before debugging. ${error.message}`);
    }
    if (current !== input.sha256) {
      throw new Error(`Cyna build input changed: ${resolved}. Rebuild before debugging.`);
    }
    inputs.push({ ...input, path: resolved });
  }
  return { manifest, root, inputs, sourceMap: sourceMapFor(manifest, root) };
}

async function verifyBuild(program, options = {}) {
  const verified = await validateBuild(program, options);
  return verified ? verified.manifest : null;
}

async function identity(file) {
  try {
    const stat = await fs.stat(file, { bigint: true });
    return `${stat.ino}:${stat.ctimeNs}`;
  } catch (error) {
    if (error.code === "ENOENT") return null;
    throw error;
  }
}

async function build(root, compiler, output, token, log, sources = new Map()) {
  const before = await identity(path.join(root, output));
  const started = Date.now();
  const dependencies = new Set();
  const command = ["build", ".", "--output", output, "--verbose"];
  log.appendLine(`${compiler} ${command.join(" ")}`);
  await new Promise((resolve, reject) => {
    const child = cp.spawn(compiler, command, { cwd: root });
    const cancellation = token.onCancellationRequested(() => child.kill());
    if (token.isCancellationRequested) child.kill();
    for (const stream of [child.stdout, child.stderr]) {
      stream.setEncoding("utf8");
      let partial = "";
      stream.on("data", chunk => {
        log.append(chunk);
        const lines = (partial + chunk).split("\n");
        partial = lines.pop();
        for (const line of lines) {
          const match = /^loading module \S+ from (\/.*\.cy)$/.exec(line);
          if (match && !sources.has(match[1])) dependencies.add(match[1]);
        }
      });
    }
    child.on("error", reject);
    child.on("close", code => {
      cancellation.dispose();
      if (code === 0 && !token.isCancellationRequested) resolve();
      else reject(new Error("Cyna build failed or was cancelled. See Cyna Debug output."));
    });
  });
  const after = await identity(path.join(root, output));
  if (!after || before === after) throw new Error("Cyna did not publish a new executable.");
  for (const file of dependencies) {
    sources.set(file, await fingerprint(file));
    if ((await fs.stat(file)).ctimeMs >= started) throw new Error(`${file} changed during the build.`);
  }
}

async function loadedExecutables(pid) {
  const { stdout } = await execFile("/usr/sbin/lsof", ["-a", "-p", String(pid), "-d", "txt", "-Fn"]);
  return stdout.split("\n")
    .filter(line => line.startsWith("n"))
    .map(line => line.slice(1))
    .filter(file => file && file !== "/usr/lib/dyld");
}

async function processStartTime(pid) {
  try {
    const { stdout } = await execFile("/bin/ps", ["-p", String(pid), "-o", "lstart="], {
      env: { ...process.env, LC_ALL: "C" },
    });
    const started = Date.parse(stdout.trim());
    return Number.isNaN(started) ? null : started;
  } catch {
    return null;
  }
}

async function verifyAttachedProcess(program, pid, options = {}) {
  const processId = Number(pid);
  if (!Number.isInteger(processId) || processId <= 0) {
    throw new Error("Attach requires a positive process ID (pid).");
  }
  let candidates;
  try {
    candidates = await loadedExecutables(processId);
  } catch (error) {
    return { verified: false, reason: `cannot read the loaded image for process ${processId}: ${error.message}` };
  }
  if (candidates.length === 0) {
    return { verified: false, reason: `cannot read the loaded image for process ${processId}` };
  }
  const selected = await fs.realpath(program).catch(error => {
    throw new Error(`Cannot find the selected Cyna executable ${program}. ${error.message}`);
  });
  const manifest = options.manifest || null;
  const selectedHash = await fingerprint(selected);
  const expected = manifest?.artifacts?.executable?.sha256 || selectedHash;
  if (manifest && expected !== selectedHash) {
    throw new Error("The selected Cyna executable does not match the debug manifest. Rebuild or select the matching program before attaching.");
  }
  let loaded = null;
  for (const candidate of candidates) {
    const real = await fs.realpath(candidate).catch(() => candidate);
    if (await fingerprint(real).catch(() => null) === expected) {
      loaded = real;
      break;
    }
  }
  if (!loaded) {
    throw new Error(`Process ${processId} is not running the selected Cyna executable. Stop it or select the matching program before attaching.`);
  }
  if (!manifest) {
    return { verified: false, path: loaded, reason: "no Cyna debug manifest describes the selected build" };
  }
  const started = await processStartTime(processId);
  if (started !== null) {
    const stat = await fs.stat(loaded);
    if (stat.mtimeMs > started + 1000) {
      return { verified: false, path: loaded, reason: "the loaded executable changed after the process started" };
    }
  }
  return { verified: true, path: loaded };
}

function register(vscode, context, resolveCompiler) {
  const log = vscode.window.createOutputChannel("Cyna Debug");
  const initial = { name: "Debug Cyna project", type: "cyna", request: "launch", args: [] };
  const pending = new Map();
  const sessions = new Map();
  const provider = {
    provideDebugConfigurations: () => [{ ...initial }],
    resolveDebugConfiguration(folder, config) {
      return config.type ? config : { ...initial };
    },
    async resolveDebugConfigurationWithSubstitutedVariables(folder, config, token) {
      if (!vscode.workspace.isTrusted) throw new Error("Cyna debugging requires a trusted workspace.");
      const request = config.request || "launch";
      if (!folder || folder.uri.scheme !== "file" || !["launch", "attach"].includes(request)) {
        throw new Error("Open a local Cyna project folder and choose Launch or Attach.");
      }
      if (process.platform !== "darwin" || process.arch !== "arm64") {
        throw new Error("Cyna debugging currently supports Apple silicon Macs.");
      }
      const root = folder.uri.fsPath;
      const defaultOutput = path.join("build", `${path.basename(root)}-debug`);
      const sourceRoot = config.sourceRoot ? path.resolve(root, config.sourceRoot) : undefined;
      if (sourceRoot) {
        const stat = await fs.stat(sourceRoot).catch(() => null);
        if (!stat || !stat.isDirectory()) throw new Error(`Cyna sourceRoot is not a directory: ${sourceRoot}`);
      }
      const compiler = config.compiler || resolveCompiler(folder.uri).command;
      const adapter = (await execFile("/usr/bin/xcrun", ["-f", "lldb-dap"])).stdout.trim();
      const configuredMap = Array.isArray(config.sourceMap) ? config.sourceMap : [];

      if (request === "attach") {
        const pid = Number(config.pid);
        if (!Number.isInteger(pid) || pid <= 0) throw new Error("Attach requires a positive process ID (pid).");
        const program = config.program ? path.resolve(root, config.program) : path.join(root, defaultOutput);
        if (pending.has(program) || [...sessions.values()].some(session => session.program === program)) {
          throw new Error("A Cyna debug build or session is already active for this project.");
        }
        await fs.access(program).catch(error => {
          throw new Error(`Cannot find the Cyna executable ${program}. Build it with Debug Cyna project first or set program. ${error.message}`);
        });
        pending.set(program, null);
        try {
          let identity;
          try {
            identity = await compilerIdentity(compiler);
          } catch (error) {
            log.appendLine(error.message);
          }
          const sources = await snapshot(root);
          const verified = await validateBuild(program, {
            compilerIdentity: identity,
            requireSymbols: true,
            sourceRoot,
            allowMissing: true,
          });
          const inputPaths = new Set(verified ? verified.inputs.map(input => input.path) : []);
          const tracked = new Set([...sources.keys(), ...inputPaths]);
          checkBuffers(root, tracked, vscode.workspace.textDocuments);
          const attached = await verifyAttachedProcess(program, pid, { manifest: verified?.manifest });
          let configName = config.name;
          if (!attached.verified) {
            const message = `Cyna attach is unverified: ${attached.reason}. Breakpoints may not match the running program.`;
            log.appendLine(message);
            vscode.window.showWarningMessage(message);
            configName = `${config.name || "Attach to Cyna process"} (unverified)`;
          }
          const sourceMap = verified ? [...verified.sourceMap, ...configuredMap] : [...configuredMap];
          const state = {
            mode: "attach",
            adapter,
            sources,
            inputPaths,
            root,
            program,
            pid,
            compilerIdentity: identity,
            manifest: verified?.manifest,
            sourceRoot: verified?.root,
            verification: attached,
          };
          pending.set(program, state);
          setTimeout(() => {
            if (pending.get(program) === state) pending.delete(program);
          }, 60000).unref();
          return {
            ...config,
            name: configName,
            compiler: undefined,
            sourceRoot: undefined,
            program,
            pid,
            cwd: root,
            ...(sourceMap.length ? { sourceMap } : {}),
          };
        } catch (error) {
          log.appendLine(error.message);
          log.show(true);
          throw error;
        } finally {
          if (!pending.get(program)) pending.delete(program);
        }
      }

      const program = path.join(root, defaultOutput);
      if (pending.has(program) || [...sessions.values()].some(session => session.program === program)) {
        throw new Error("A Cyna debug build or session is already active for this project.");
      }
      pending.set(program, null);
      try {
        await fs.access(path.join(root, "cyna.toml"));
        const sources = await snapshot(root);
        checkBuffers(root, sources, vscode.workspace.textDocuments);
        await vscode.window.withProgress({
          location: vscode.ProgressLocation.Notification,
          title: `Building ${path.basename(root)} for debugging`,
          cancellable: true,
        }, (_, cancel) => {
          const controller = new vscode.CancellationTokenSource();
          const listeners = [token, cancel].map(item => item.onCancellationRequested(() => controller.cancel()));
          if (token.isCancellationRequested || cancel.isCancellationRequested) controller.cancel();
          return build(root, compiler, defaultOutput, controller.token, log, sources).finally(() => {
            listeners.forEach(listener => listener.dispose());
            controller.dispose();
          });
        });
        if (token.isCancellationRequested) return undefined;
        const identity = await compilerIdentity(compiler);
        const verified = await validateBuild(program, {
          compilerIdentity: identity,
          requireSymbols: true,
          sourceRoot,
        });
        const inputPaths = new Set(verified.inputs.map(input => input.path));
        const sourceMap = [...verified.sourceMap, ...configuredMap];
        const state = {
          mode: "launch",
          adapter,
          sources,
          inputPaths,
          root,
          program,
          compilerIdentity: identity,
          manifest: verified.manifest,
          sourceRoot: verified.root,
        };
        pending.set(program, state);
        setTimeout(() => {
          if (pending.get(program) === state) pending.delete(program);
        }, 60000).unref();
        return {
          ...config,
          compiler: undefined,
          sourceRoot: undefined,
          program,
          cwd: root,
          ...(sourceMap.length ? { sourceMap } : {}),
        };
      } catch (error) {
        log.appendLine(error.message);
        log.show(true);
        throw error;
      } finally {
        if (!pending.get(program)) pending.delete(program);
      }
    },
  };
  const factory = {
    async createDebugAdapterDescriptor(session) {
      const program = session.configuration.program;
      const state = pending.get(program);
      if (!state) throw new Error("Start a fresh Cyna debug launch or attach.");
      try {
        if (state.mode === "attach") {
          if (state.manifest) {
            await validateBuild(program, {
              compilerIdentity: state.compilerIdentity,
              requireSymbols: true,
              sourceRoot: state.sourceRoot,
            });
            const tracked = new Set([...state.sources.keys(), ...state.inputPaths]);
            checkBuffers(state.root, tracked, vscode.workspace.textDocuments);
          }
          const attached = await verifyAttachedProcess(program, state.pid, { manifest: state.manifest });
          if (!attached.verified && state.verification?.verified) {
            throw new Error(`Cyna attach is no longer verified: ${attached.reason}`);
          }
        } else {
          await verifySources(state.root, state.sources, vscode.workspace.textDocuments);
          await verifyBuild(program, {
            compilerIdentity: state.compilerIdentity,
            requireSymbols: true,
            sourceRoot: state.sourceRoot,
          });
          const tracked = new Set([...state.sources.keys(), ...state.inputPaths]);
          checkBuffers(state.root, tracked, vscode.workspace.textDocuments);
        }
        sessions.set(session.id, state);
        return new vscode.DebugAdapterExecutable(state.adapter);
      } finally {
        pending.delete(program);
      }
    },
  };
  context.subscriptions.push(log,
    vscode.debug.registerDebugConfigurationProvider("cyna", provider),
    vscode.debug.registerDebugAdapterDescriptorFactory("cyna", factory),
    vscode.debug.onDidTerminateDebugSession(session => sessions.delete(session.id)),
    vscode.workspace.onDidChangeTextDocument(event => {
      if (!event.contentChanges.length) return;
      for (const state of sessions.values()) {
        const file = event.document.uri.fsPath;
        if (state.warned || (!state.sources.has(file) && !state.inputPaths.has(file))) continue;
        state.warned = true;
        vscode.window.showWarningMessage(state.mode === "attach"
          ? "Cyna source changed. The attached program uses the previous build. Stop and build again to map the new sources."
          : "Cyna source changed. The running program uses the previous build. Stop and press F5 to rebuild.");
      }
    }));
}

module.exports = {
  register,
  snapshot,
  verifySources,
  verifySymbols,
  compilerIdentity,
  manifestPath,
  verifyBuild,
  validateBuild,
  resolveSourceRoot,
  resolveInputPath,
  sourceMapFor,
  verifyAttachedProcess,
  build,
};
