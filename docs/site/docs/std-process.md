# std.process

`std.process` reads process state, environment variables, and runs child
processes.

Available on macOS arm64, Linux x86-64, and Windows x86-64.

```cyna
import { CommandBuilder, ProcessError, Stdio, command, getenv } from std.process;
```

## Environment variables

Use `getenv(key)` to read one variable. It returns the current value, or `none`
when the variable is not set. `setenv()`, `unsetenv()`, and
`clear_environment()` change the process environment immediately.

These functions do not cache the environment. Applications that read several
settings should use `std.config`, which loads an environment snapshot into its
typed process-wide cache. Use `std.process.setenv()` to change the real
environment, then `std.config.refresh()` when the cached settings should read
the new values.

```cyna
import { getenv } from std.process;

fn has_debug_setting(): bool {
    if getenv("DEBUG") is value {
        return value != "";
    }
    return false;
}
```

Use `environment()` when you need to list variables. It returns an owned
snapshot of all current entries, so later environment changes do not alter the
list you already have.

```cyna
import { environment, ProcessError } from std.process;

fn has_debug_setting(): bool ! ProcessError {
    const pairs = environment()!;
    for pair in pairs {
        if pair.key == "DEBUG" {
            return true;
        }
    }
    return false;
}
```

Environment changes affect the whole process and the defaults inherited by
programs it starts later. They are not a synchronization mechanism between
threads.

## Types

### `EnvPair`

| Field | Type | Meaning |
| --- | --- | --- |
| `key` | `string` | Variable name. |
| `value` | `string` | Variable value. |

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
An invalid stream reports `ProcessError.invalid_utf8`. Decode a stream once and
reuse the resulting string rather than calling the method repeatedly in a loop.

### `CommandBuilder`

An owned child-process configuration for one command. Configuration methods
consume the builder and return the updated value, so fluent chains move the
existing argument and environment storage instead of cloning it. `run()`,
`run_with_output()`, and `spawn()` also consume the builder; build a fresh
command for another run.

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
| `args` | `fn args(): []const string` | Returns a cached borrowed view of the command-line arguments. |
| `getenv` | `fn getenv(key: string): ?string` | Reads one current environment variable. |
| `setenv` | `fn setenv(key: string, value: string): void ! ProcessError` | Sets one process environment variable. |
| `unsetenv` | `fn unsetenv(key: string): void ! ProcessError` | Removes one process environment variable. |
| `clear_environment` | `fn clear_environment(): void ! ProcessError` | Removes every process environment variable. |
| `environment` | `fn environment(): List<EnvPair> ! ProcessError` | Returns an owned snapshot of the process environment. |
| `cwd` | `fn cwd(): string ! ProcessError` | Returns the current working directory. |
| `exe_path` | `fn exe_path(): string ! ProcessError` | Returns the current executable path. |
| `pid` | `fn pid(): u32 ! ProcessError` | Returns the current process ID. |
| `parent_pid` | `fn parent_pid(): ?u32 ! ProcessError` | Returns the parent process ID, if available. |
| `stdin_is_tty` | `fn stdin_is_tty(): bool ! ProcessError` | Reports whether standard input is a terminal. |
| `stdout_is_tty` | `fn stdout_is_tty(): bool ! ProcessError` | Reports whether standard output is a terminal. |
| `stderr_is_tty` | `fn stderr_is_tty(): bool ! ProcessError` | Reports whether standard error is a terminal. |
| `exit` | `fn exit(code: i32): void` | Ends the process immediately. |

Host arguments, environment names and values, the current directory, and the
executable path are converted to UTF-8 strings. Invalid native sequences are
replaced with `�`. A path returned this way may not name the same file when
passed back to the OS. Lossless native-string support is planned separately.

`args()` reads the native argument table once and keeps the result for the
process lifetime. Repeated calls return the same borrowed slice without
re-reading the operating system or allocating. The strings remain valid until
the process exits; clone an element when an owned string is needed.

## Instance methods

### `CommandBuilder`

Each configuration method consumes the current builder and returns the updated
builder. The result can be chained or reassigned, but one builder cannot branch
into two live commands.

| Method | Signature | Description |
| --- | --- | --- |
| `arg` | `fn arg(self: CommandBuilder, value: string): CommandBuilder` | Consumes the builder and adds one argument. |
| `args` | `fn args(self: CommandBuilder, values: []const string): CommandBuilder` | Consumes the builder and adds several arguments. |
| `cwd` | `fn cwd(self: CommandBuilder, path: string): CommandBuilder` | Consumes the builder and sets the child's working directory. |
| `env` | `fn env(self: CommandBuilder, key: string, value: string): CommandBuilder` | Consumes the builder and adds one environment variable. |
| `clear_env` | `fn clear_env(self: CommandBuilder): CommandBuilder` | Consumes the builder and starts with an empty environment. |
| `stdin` | `fn stdin(self: CommandBuilder, mode: Stdio): CommandBuilder` | Consumes the builder and configures standard input. |
| `stdout` | `fn stdout(self: CommandBuilder, mode: Stdio): CommandBuilder` | Consumes the builder and configures standard output. |
| `stderr` | `fn stderr(self: CommandBuilder, mode: Stdio): CommandBuilder` | Consumes the builder and configures standard error. |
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
    const result = command("cyna")!.arg("version").run();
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
