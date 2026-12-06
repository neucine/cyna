# std.process

`std.process` reads process state, environment variables, and runs child
processes.

Available on macOS arm64, Linux x86-64, and Windows x86-64.

```cyna
import { CommandBuilder, Env, ProcessError, Stdio, command } from std.process;
```

## Types

### `EnvPair`

| Field | Type | Meaning |
| --- | --- | --- |
| `key` | `string` | Variable name. |
| `value` | `string` | Variable value. |

### `Env`

`Env` is a snapshot of the current process environment. Create it with
`Env.load()`. Read a variable with `env[key]`; the result is the value from the
snapshot, or `none` when the key is absent.

`set()`, `unset()`, `clear()`, and `env[key] = value` change both the snapshot
and the process environment. Indexed reads, iteration, and the `env[..]` slice
view use the snapshot, so they stay consistent with each other. Call
`refresh()` when something else may have changed the process environment and
you want to read the current state again.

`env[..]` returns a borrowed, read-only view of the snapshot. It does not copy
the pairs. Clone the slice when the caller needs to keep the pairs after the
`Env` changes or goes out of scope.

Iteration keeps the environment's order:

```cyna
import { Env, ProcessError } from std.process;

fn has_debug_setting(): bool ! ProcessError {
    const env = try Env.load();
    for pair in env {
        if pair.key == "DEBUG" {
            return true;
        }
    }
    return false;
}
```

The index setter cannot return an error, so `env[key] = value` panics if the
operating system rejects the change. Use `env.set(key, value)` when the caller
should handle that failure.

### `ExitStatus`

| Field | Type | Meaning |
| --- | --- | --- |
| `code` | `?i32` | Exit code, or `none` when the platform cannot express one. |
| `success` | `bool` | Whether the child exited successfully. |

### `Output`

| Field | Type | Meaning |
| --- | --- | --- |
| `status` | `ExitStatus` | Child exit status. |
| `stdout` | `[:]u8` | Owned standard output bytes. |
| `stderr` | `[:]u8` | Owned standard error bytes. |

Captured output is kept as bytes because a program does not have to produce
UTF-8. Empty output is stored as an empty buffer. The `stdout_text()` and
`stderr_text()` methods validate one stream on demand and return a `string`.
An invalid stream reports `ProcessError.invalid_utf8`.

### `CommandBuilder`

An immutable child-process configuration. Each configuration method returns a
new builder.

### `Process`

An owned handle to a running program returned by `CommandBuilder.spawn()`.
Dropping an unwaited handle closes pipes still owned by it and leaves the
program running. The hosted runtime collects its eventual exit without
blocking the caller. Use `wait()` when the caller needs the status.

`ProcessStdin` implements `io.Writer`. `ProcessStdout` and `ProcessStderr`
implement `io.Reader`. Each transferred pipe is owned by the value returned
from `Process`. Call `close()` when closing early matters; otherwise the pipe
closes when its owner is dropped.

### `Stdio`

| Case | Meaning |
| --- | --- |
| `inherit` | Use the parent's stream. |
| `null` | Discard the stream. |
| `piped` | Capture or connect the stream. |

## Static functions

Call these through the module or an imported name.

| Function | Signature | Description |
| --- | --- | --- |
| `command` | `fn command(program: string): CommandBuilder` | Starts a child-process configuration. |
| `args` | `fn args(): List<string>` | Returns an owned list of command-line arguments. |
| `cwd` | `fn cwd(): string ! ProcessError` | Returns the current working directory. |
| `exe_path` | `fn exe_path(): string ! ProcessError` | Returns the current executable path. |
| `pid` | `fn pid(): u32 ! ProcessError` | Returns the current process ID. |
| `parent_pid` | `fn parent_pid(): ?u32 ! ProcessError` | Returns the parent process ID, if available. |
| `stdin_is_tty` | `fn stdin_is_tty(): bool ! ProcessError` | Reports whether standard input is a terminal. |
| `stdout_is_tty` | `fn stdout_is_tty(): bool ! ProcessError` | Reports whether standard output is a terminal. |
| `stderr_is_tty` | `fn stderr_is_tty(): bool ! ProcessError` | Reports whether standard error is a terminal. |
| `exit` | `fn exit(code: i32): void` | Ends the process immediately. |

Environment operations live on `Env`.

Host arguments, environment names and values, the current directory, and the
executable path are converted to UTF-8 strings. Invalid native sequences are
replaced with `�`. A path returned this way may not name the same file when
passed back to the OS. Lossless native-string support is planned separately.

## Instance methods

### `Env`

| Method | Signature | Description |
| --- | --- | --- |
| `load` | `fn load(): Env ! ProcessError` | Reads the current process environment into a new snapshot. |
| `refresh` | `fn refresh(self: &Env): void ! ProcessError` | Replaces the snapshot with the current process environment. |
| `set` | `fn set(self: &Env, key: string, value: string): void ! ProcessError` | Sets a variable in the process environment and the snapshot. |
| `unset` | `fn unset(self: &Env, key: string): void ! ProcessError` | Removes a variable from the process environment and the snapshot. |
| `clear` | `fn clear(self: &Env): void ! ProcessError` | Removes every variable in the refreshed snapshot. |

`env[key]` reads from the snapshot. `env[..]` returns a borrowed `[]const
EnvPair` view. `env[key] = value` sets the variable through `set()` and panics
on failure. A `for pair in env` loop visits each `EnvPair` in the snapshot.

### `CommandBuilder`

| Method | Signature | Description |
| --- | --- | --- |
| `arg` | `fn arg(self: CommandBuilder, value: string): CommandBuilder` | Adds one argument. |
| `args` | `fn args(self: CommandBuilder, values: []const string): CommandBuilder` | Adds several arguments. |
| `cwd` | `fn cwd(self: CommandBuilder, path: string): CommandBuilder` | Sets the child's working directory. |
| `env` | `fn env(self: CommandBuilder, key: string, value: string): CommandBuilder` | Adds one environment variable. |
| `clear_env` | `fn clear_env(self: CommandBuilder): CommandBuilder` | Starts with an empty environment. |
| `stdin` | `fn stdin(self: CommandBuilder, mode: Stdio): CommandBuilder` | Configures standard input. |
| `stdout` | `fn stdout(self: CommandBuilder, mode: Stdio): CommandBuilder` | Configures standard output. |
| `stderr` | `fn stderr(self: CommandBuilder, mode: Stdio): CommandBuilder` | Configures standard error. |
| `run` | `fn run(self: CommandBuilder, input: ?[]const u8 = none): ExitStatus ! ProcessError` | Waits for completion, optionally sending bytes to standard input. |
| `run_with_output` | `fn run_with_output(self: CommandBuilder, input: ?[]const u8 = none, max_output_bytes: ?usize = none): Output ! ProcessError` | Sends optional input, captures output and error together, and waits for completion. |
| `spawn` | `fn spawn(self: CommandBuilder): Process ! ProcessError` | Starts the program and returns an owned process handle. |

### `Process`

| Method | Signature | Description |
| --- | --- | --- |
| `stdin` | `fn stdin(self: &Process): ProcessStdin ! ProcessError` | Transfers ownership of the configured input pipe. |
| `stdout` | `fn stdout(self: &Process): ProcessStdout ! ProcessError` | Transfers ownership of the configured output pipe. |
| `stderr` | `fn stderr(self: &Process): ProcessStderr ! ProcessError` | Transfers ownership of the configured error pipe. |
| `wait` | `fn wait(self: Process): ExitStatus ! ProcessError` | Consumes the handle, closes an untransferred input pipe, and waits for exit. |
| `kill` | `fn kill(self: &Process): void ! ProcessError` | Requests immediate termination. Call `wait()` afterward to collect the status. |
| `try_wait` | `fn try_wait(self: &Process): ?ExitStatus ! ProcessError` | Returns `none` while running, or the status once it is available. |

### Process pipes

| Type | Method | Description |
| --- | --- | --- |
| `ProcessStdin` | `close(self: ProcessStdin): void ! ProcessError` | Closes the input pipe to signal end of input. |
| `ProcessStdout` | `close(self: ProcessStdout): void ! ProcessError` | Closes the output reader. |
| `ProcessStderr` | `close(self: ProcessStderr): void ! ProcessError` | Closes the error reader. |

Each configured pipe may be transferred once. `wait()` does not drain output
pipes. Read live output as the program runs or use `run_with_output()` when a
blocking capture is appropriate.

### `run_with_output`

The method captures stdout and stderr unless the builder explicitly configured
either stream as `Stdio.inherit` or `Stdio.null`. That conflict reports
`ProcessError.invalid_argument`.

`max_output_bytes` limits stdout and stderr together. When the combined output
exceeds the limit, the child is terminated and collected before
`ProcessError.output_limit_exceeded` is returned. With no limit, the library
imposes no output size ceiling.

Passing `input` requires that the builder did not call `.stdin(...)`.
Otherwise the method reports `ProcessError.invalid_argument`.

## Errors

| Error | Meaning |
| --- | --- |
| `ProcessError.not_found` | The program was not found. |
| `ProcessError.permission_denied` | The caller lacks permission to run it. |
| `ProcessError.invalid_argument` | An argument is invalid. |
| `ProcessError.invalid_utf8` | Captured data is not valid UTF-8. |
| `ProcessError.io_error` | An I/O operation failed. |
| `ProcessError.spawn_failed` | The child could not be started. |
| `ProcessError.wait_failed` | Waiting for the child failed. |
| `ProcessError.pipe_not_configured` | The requested stream was not configured as `Stdio.piped`. |
| `ProcessError.pipe_already_taken` | The requested pipe was already transferred from the process. |
| `ProcessError.output_limit_exceeded` | Combined captured output exceeded `max_output_bytes`. |

## Example

```cyna
import { ProcessError, command } from std.process;

fn has_cyna(): bool ! ProcessError {
    const result = try command("cyna").arg("version").run();
    return result.success;
}
```

Capture bytes and decode only when text is needed:

```cyna
import { ProcessError, command } from std.process;

fn read_version(): string ! ProcessError {
    const result = command("cyna").arg("version").run_with_output() catch (problem) {
        throw problem;
    };
    if not result.status.success {
        throw ProcessError.io_error;
    }
    return result.stdout_text();
}
```

Read live output through a process handle:

```cyna
import std.io;
import { ProcessError, Stdio, command } from std.process;

fn read_line_output(): List<u8> ! ProcessError {
    var process = command("tool").stdout(Stdio.piped).spawn() catch (problem) {
        throw problem;
    };
    var output = process.stdout() catch (problem) {
        throw problem;
    };
    const bytes = io.read_to_end(&output, 4096) catch (problem) {
        throw ProcessError.io_error;
    };
    output.close() catch (problem) {
        throw problem;
    };
    const status = process.wait() catch (problem) {
        throw problem;
    };
    if not status.success {
        throw ProcessError.io_error;
    }
    return bytes;
}
```
