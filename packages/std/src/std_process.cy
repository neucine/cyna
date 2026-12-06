//! Processes, environment variables, command arguments, and pipes.

import std.io;

pub enum ProcessError: i32 {
    not_found = 0,
    permission_denied,
    invalid_argument,
    invalid_utf8,
    io_error,
    spawn_failed,
    wait_failed,
    pipe_not_configured,
    pipe_already_taken,
    output_limit_exceeded,
}

pub enum Stdio: i32 {
    inherit = 0,
    null,
    piped,
}

pub struct EnvPair {
    pub key: string;
    pub value: string;
}

impl EnvPair: Clone {
    fn clone(self: &const EnvPair): EnvPair {
        return EnvPair {
            key: self.key.clone(),
            value: self.value.clone(),
        };
    }
}

pub struct Env {
    pairs: List<EnvPair>;

    pub fn load(): Env ! ProcessError {
        return Env {
            pairs: try load_env_pairs()
        };
    }

    pub fn refresh(self: &Env): void ! ProcessError {
        self.pairs = try load_env_pairs();
        return;
    }

    pub fn clear(self: &Env): void ! ProcessError {
        try self.refresh();
        var index: usize = 0;
        while index < self.pairs.len() {
            try env_unset(self.pairs[index].key);
            index = index + 1;
        }
        self.pairs.clear();
        return;
    }

    pub fn unset(self: &Env, key: string): void ! ProcessError {
        try env_unset(key);
        if find_env_pair(&self.pairs, key) is found {
            remove_env_pair(&self.pairs, found);
        }
        return;
    }

    @syntax.index
    pub fn index(self: &const Env, key: string): ?string {
        if find_env_pair(&self.pairs, key) is found {
            return self.pairs.storage[found].value.clone();
        }
        return none;
    }

    pub fn set(self: &Env, key: string, value: string): void ! ProcessError {
        try env_set(key, value);
        if find_env_pair(&self.pairs, key) is found {
            self.pairs.index_set(found, EnvPair {
                key: key,
                value: value
            });
        } else {
            self.pairs.push(EnvPair {
                key: key,
                value: value
            });
        }
        return;
    }

    @syntax.index_set
    pub fn index_set(self: &Env, key: string, value: string): void {
        self.set(key, value) catch (problem) {
            const ignored = problem;
            panic("std.process Env index assignment failed");
        };
    }

    @syntax.slice_view
    pub fn view(self: &const Env): []const EnvPair {
        return self.pairs.view();
    }

    @syntax.iter
    pub fn iter(self: &const Env): EnvIter {
        return EnvIter {
            length: self.pairs.len(),
            index: 0
        };
    }

    @syntax.iter_has_next
    pub fn iter_has_next(self: &const Env, state: &const EnvIter): bool {
        return state.index < state.length;
    }

    @syntax.iter_next
    pub fn iter_next(self: &const Env, state: &EnvIter): usize {
        const value = state.index;
        state.index = state.index + 1;
        return value;
    }

    @syntax.iter_item
    pub fn iter_item(self: &const Env, cursor: usize): &const EnvPair {
        return &self.pairs.storage[cursor];
    }
}

pub struct EnvIter {
    pub length: usize;
    pub index: usize;
}

fn find_env_pair(pairs: &const List<EnvPair>, key: string): ?usize {
    var index: usize = 0;
    while index < pairs.len() {
        if pairs.storage[index].key == key {
            return index;
        }
        index = index + 1;
    }
    return none;
}

fn load_env_pairs(): List<EnvPair> !ProcessError {
    const entries = try env_entries_dense();
    if entries.len() % 2 != 0 {
        throw ProcessError.io_error;
    }
    var pairs: List<EnvPair> = [];
    var index: usize = 0;
    while index < entries.len() {
        pairs.push(EnvPair {
            key: entries[index].clone(),
            value: entries[index + 1].clone(),
        });
        index = index + 2;
    }
    return pairs;
}

fn remove_env_pair(pairs: &List<EnvPair>, index: usize): void {
    const last = pairs.pop();
    if index < pairs.len() {
        pairs.storage[index] = last;
    }
}

pub struct ExitStatus {
    pub code: ?i32;
    pub success: bool;
}

pub struct Output {
    pub status: ExitStatus;
    pub stdout: [:]u8;
    pub stderr: [:]u8;

    pub fn stdout_text(self: &const Output): string ! ProcessError {
        return string.from(self.stdout[..]) catch (problem) {
            const ignored = problem;
            throw ProcessError.invalid_utf8;
        };
    }

    pub fn stderr_text(self: &const Output): string ! ProcessError {
        return string.from(self.stderr[..]) catch (problem) {
            const ignored = problem;
            throw ProcessError.invalid_utf8;
        };
    }
}

struct RawCommandBuilder {
    program: string;
    argv: []const string;
    cwd_path: ?string;
    env_pairs: []const EnvPair;
    clear_env_flag: bool;
    stdin_mode: Stdio;
    stdout_mode: Stdio;
    stderr_mode: Stdio;
    stdin_configured: bool;
    stdout_configured: bool;
    stderr_configured: bool;
}

pub struct CommandBuilder {
    pub program: string;
    pub argv: List<string>;
    pub cwd_path: ?string;
    pub env_pairs: List<EnvPair>;
    pub clear_env_flag: bool;
    pub stdin_mode: Stdio;
    pub stdout_mode: Stdio;
    pub stderr_mode: Stdio;
    pub stdin_configured: bool;
    pub stdout_configured: bool;
    pub stderr_configured: bool;

    pub fn arg(self: CommandBuilder, value: string): CommandBuilder {
        var next_argv = self.argv.clone();
        next_argv.push(value);
        return CommandBuilder {
            program: self.program,
            argv: next_argv,
            cwd_path: self.cwd_path,
            env_pairs: self.env_pairs.clone(),
            clear_env_flag: self.clear_env_flag,
            stdin_mode: self.stdin_mode,
            stdout_mode: self.stdout_mode,
            stderr_mode: self.stderr_mode,
            stdin_configured: self.stdin_configured,
            stdout_configured: self.stdout_configured,
            stderr_configured: self.stderr_configured,
        };
    }

    pub fn args(self: CommandBuilder, values: []const string): CommandBuilder {
        var next_argv = self.argv.clone();
        for value in values {
            next_argv.push(value);
        }
        return CommandBuilder {
            program: self.program,
            argv: next_argv,
            cwd_path: self.cwd_path,
            env_pairs: self.env_pairs.clone(),
            clear_env_flag: self.clear_env_flag,
            stdin_mode: self.stdin_mode,
            stdout_mode: self.stdout_mode,
            stderr_mode: self.stderr_mode,
            stdin_configured: self.stdin_configured,
            stdout_configured: self.stdout_configured,
            stderr_configured: self.stderr_configured,
        };
    }

    pub fn cwd(self: CommandBuilder, path: string): CommandBuilder {
        return CommandBuilder {
            program: self.program,
            argv: self.argv.clone(),
            cwd_path: path,
            env_pairs: self.env_pairs.clone(),
            clear_env_flag: self.clear_env_flag,
            stdin_mode: self.stdin_mode,
            stdout_mode: self.stdout_mode,
            stderr_mode: self.stderr_mode,
            stdin_configured: self.stdin_configured,
            stdout_configured: self.stdout_configured,
            stderr_configured: self.stderr_configured,
        };
    }

    pub fn env(self: CommandBuilder, key: string, value: string): CommandBuilder {
        var next_env_pairs = self.env_pairs.clone();
        next_env_pairs.push(EnvPair {
            key: key,
            value: value,
        });
        return CommandBuilder {
            program: self.program,
            argv: self.argv.clone(),
            cwd_path: self.cwd_path,
            env_pairs: next_env_pairs,
            clear_env_flag: self.clear_env_flag,
            stdin_mode: self.stdin_mode,
            stdout_mode: self.stdout_mode,
            stderr_mode: self.stderr_mode,
            stdin_configured: self.stdin_configured,
            stdout_configured: self.stdout_configured,
            stderr_configured: self.stderr_configured,
        };
    }

    pub fn clear_env(self: CommandBuilder): CommandBuilder {
        return CommandBuilder {
            program: self.program,
            argv: self.argv.clone(),
            cwd_path: self.cwd_path,
            env_pairs: [],
            clear_env_flag: true,
            stdin_mode: self.stdin_mode,
            stdout_mode: self.stdout_mode,
            stderr_mode: self.stderr_mode,
            stdin_configured: self.stdin_configured,
            stdout_configured: self.stdout_configured,
            stderr_configured: self.stderr_configured,
        };
    }

    pub fn stdin(self: CommandBuilder, mode: Stdio): CommandBuilder {
        return CommandBuilder {
            program: self.program,
            argv: self.argv.clone(),
            cwd_path: self.cwd_path,
            env_pairs: self.env_pairs.clone(),
            clear_env_flag: self.clear_env_flag,
            stdin_mode: mode,
            stdout_mode: self.stdout_mode,
            stderr_mode: self.stderr_mode,
            stdin_configured: true,
            stdout_configured: self.stdout_configured,
            stderr_configured: self.stderr_configured,
        };
    }

    pub fn stdout(self: CommandBuilder, mode: Stdio): CommandBuilder {
        return CommandBuilder {
            program: self.program,
            argv: self.argv.clone(),
            cwd_path: self.cwd_path,
            env_pairs: self.env_pairs.clone(),
            clear_env_flag: self.clear_env_flag,
            stdin_mode: self.stdin_mode,
            stdout_mode: mode,
            stderr_mode: self.stderr_mode,
            stdin_configured: self.stdin_configured,
            stdout_configured: true,
            stderr_configured: self.stderr_configured,
        };
    }

    pub fn stderr(self: CommandBuilder, mode: Stdio): CommandBuilder {
        return CommandBuilder {
            program: self.program,
            argv: self.argv.clone(),
            cwd_path: self.cwd_path,
            env_pairs: self.env_pairs.clone(),
            clear_env_flag: self.clear_env_flag,
            stdin_mode: self.stdin_mode,
            stdout_mode: self.stdout_mode,
            stderr_mode: mode,
            stdin_configured: self.stdin_configured,
            stdout_configured: self.stdout_configured,
            stderr_configured: true,
        };
    }

    pub fn run(self: CommandBuilder, input: ?[]const u8 = none): ExitStatus ! ProcessError {
        const raw = RawCommandBuilder {
            program: self.program,
            argv: self.argv.storage[..],
            cwd_path: self.cwd_path,
            env_pairs: self.env_pairs.storage[..],
            clear_env_flag: self.clear_env_flag,
            stdin_mode: self.stdin_mode,
            stdout_mode: self.stdout_mode,
            stderr_mode: self.stderr_mode,
            stdin_configured: self.stdin_configured,
            stdout_configured: self.stdout_configured,
            stderr_configured: self.stderr_configured,
        };
        if input is bytes {
            const status = run_with_input_raw(raw, bytes) catch (code) {
                drop raw;
                throw code;
            };
            drop raw;
            return status;
        }
        const status = run_raw(raw) catch (code) {
            drop raw;
            throw code;
        };
        drop raw;
        return status;
    }

    pub fn run_with_output(
        self: CommandBuilder,
        input: ?[]const u8 = none,
        max_output_bytes: ?usize = none
    ): Output ! ProcessError {
        const raw = RawCommandBuilder {
            program: self.program,
            argv: self.argv.storage[..],
            cwd_path: self.cwd_path,
            env_pairs: self.env_pairs.storage[..],
            clear_env_flag: self.clear_env_flag,
            stdin_mode: self.stdin_mode,
            stdout_mode: self.stdout_mode,
            stderr_mode: self.stderr_mode,
            stdin_configured: self.stdin_configured,
            stdout_configured: self.stdout_configured,
            stderr_configured: self.stderr_configured,
        };
        if input is bytes {
            if max_output_bytes is limit {
                const out = run_with_output_raw(raw, bytes, true, limit, true) catch (code) {
                    drop raw;
                    throw code;
                };
                drop raw;
                return out;
            }
            const out = run_with_output_raw(raw, bytes, true, 0, false) catch (code) {
                drop raw;
                throw code;
            };
            drop raw;
            return out;
        }
        if max_output_bytes is limit {
            const out = run_with_output_raw(raw, "".bytes(), false, limit, true) catch (code) {
                drop raw;
                throw code;
            };
            drop raw;
            return out;
        }
        const out = run_with_output_raw(raw, "".bytes(), false, 0, false) catch (code) {
            drop raw;
            throw code;
        };
        drop raw;
        return out;
    }

    pub fn spawn(self: CommandBuilder): Process ! ProcessError {
        const raw = RawCommandBuilder {
            program: self.program,
            argv: self.argv.storage[..],
            cwd_path: self.cwd_path,
            env_pairs: self.env_pairs.storage[..],
            clear_env_flag: self.clear_env_flag,
            stdin_mode: self.stdin_mode,
            stdout_mode: self.stdout_mode,
            stderr_mode: self.stderr_mode,
            stdin_configured: self.stdin_configured,
            stdout_configured: self.stdout_configured,
            stderr_configured: self.stderr_configured,
        };
        const process = spawn_raw(raw) catch (code) {
            drop raw;
            throw code;
        };
        drop raw;
        return process;
    }
}

@ownership.owned
pub struct ProcessStdin {
    raw: c_size_t;

    pub fn close(self: ProcessStdin): void ! ProcessError {
        try pipe_close_raw(self.raw);
        return;
    }
}

impl ProcessStdin: io.Writer {
    fn write(self: &ProcessStdin, data: []const u8): usize ! io.IoError {
        return try pipe_write_raw(self.raw, data);
    }
}

@ownership.owned
pub struct ProcessStdout {
    raw: c_size_t;

    pub fn close(self: ProcessStdout): void ! ProcessError {
        try pipe_close_raw(self.raw);
        return;
    }
}

impl ProcessStdout: io.Reader {
    fn read(self: &ProcessStdout, dest: []u8): usize ! io.IoError {
        return try pipe_read_raw(self.raw, dest);
    }
}

@ownership.owned
pub struct ProcessStderr {
    raw: c_size_t;

    pub fn close(self: ProcessStderr): void ! ProcessError {
        try pipe_close_raw(self.raw);
        return;
    }
}

impl ProcessStderr: io.Reader {
    fn read(self: &ProcessStderr, dest: []u8): usize ! io.IoError {
        return try pipe_read_raw(self.raw, dest);
    }
}

@ownership.owned
pub struct Process {
    raw: c_size_t;

    pub fn stdin(self: &Process): ProcessStdin ! ProcessError {
        return ProcessStdin {
            raw: try take_stdin_raw(self.raw)
        };
    }

    pub fn stdout(self: &Process): ProcessStdout ! ProcessError {
        return ProcessStdout {
            raw: try take_stdout_raw(self.raw)
        };
    }

    pub fn stderr(self: &Process): ProcessStderr ! ProcessError {
        return ProcessStderr {
            raw: try take_stderr_raw(self.raw)
        };
    }

    pub fn wait(self: Process): ExitStatus ! ProcessError {
        return wait_raw(self.raw);
    }

    pub fn kill(self: &Process): void ! ProcessError {
        try kill_raw(self.raw);
        return;
    }

    pub fn try_wait(self: &Process): ?ExitStatus ! ProcessError {
        return try try_wait_raw(self.raw);
    }
}

pub extern c fn cwd(): string ! ProcessError;
pub extern c fn exe_path(): string ! ProcessError;
pub extern c fn pid(): u32 ! ProcessError;
pub extern c fn parent_pid(): ?u32 ! ProcessError;
extern c fn env_set(key: string, value: string): void ! ProcessError;
extern c fn env_unset(key: string): void ! ProcessError;
pub extern c fn stdin_is_tty(): bool ! ProcessError;
pub extern c fn stdout_is_tty(): bool ! ProcessError;
pub extern c fn stderr_is_tty(): bool ! ProcessError;
pub extern c fn exit(code: i32): void;

extern {
    c fn args_dense(): [:]string;
    c fn env_entries_dense(): [:]string ! ProcessError;
    c fn run_raw(command: RawCommandBuilder): ExitStatus ! ProcessError;
    c fn run_with_input_raw(command: RawCommandBuilder, input: []const u8): ExitStatus ! ProcessError;
    c fn run_with_output_raw(
        command: RawCommandBuilder,
        input: []const u8,
        has_input: bool,
        max_output_bytes: usize,
        has_output_limit: bool
    ): Output ! ProcessError;
    c fn spawn_raw(command: RawCommandBuilder): Process ! ProcessError;
    c fn take_stdin_raw(process: c_size_t): c_size_t ! ProcessError;
    c fn take_stdout_raw(process: c_size_t): c_size_t ! ProcessError;
    c fn take_stderr_raw(process: c_size_t): c_size_t ! ProcessError;
    c fn wait_raw(process: c_size_t): ExitStatus ! ProcessError;
    c fn kill_raw(process: c_size_t): void ! ProcessError;
    c fn try_wait_raw(process: c_size_t): ?ExitStatus ! ProcessError;
    c fn pipe_close_raw(pipe: c_size_t): void ! ProcessError;
    c fn pipe_read_raw(pipe: c_size_t, dest: []u8): usize ! io.IoError;
    c fn pipe_write_raw(pipe: c_size_t, data: []const u8): usize ! io.IoError;
    c fn process_drop_raw(process: c_size_t): void;
    c fn pipe_drop_raw(pipe: c_size_t): void;
}

pub fn args(): List<string> {
    const storage = args_dense();
    const capacity = storage.len();
    return List<string> {
        storage: storage,
        capacity: capacity,
    };
}

pub fn command(program: string): CommandBuilder {
    return CommandBuilder {
        program: program,
        argv: [],
        cwd_path: none,
        env_pairs: [],
        clear_env_flag: false,
        stdin_mode: Stdio.inherit,
        stdout_mode: Stdio.inherit,
        stderr_mode: Stdio.inherit,
        stdin_configured: false,
        stdout_configured: false,
        stderr_configured: false,
    };
}
