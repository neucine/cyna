import std.io;
import std.process;
import { ProcessError, Stdio } from std.process;

fn main(): i32 {
    var child = process.command("sh")
        .arg("-c")
        .arg("cat; printf err >&2")
        .stdin(Stdio.piped)
        .stdout(Stdio.piped)
        .stderr(Stdio.piped)
        .spawn() catch (problem) {
            return 1;
        };
    var input = child.stdin() catch (problem) {
        return 2;
    };
    var stdout_pipe = child.stdout() catch (problem) {
        return 3;
    };
    var stderr_pipe = child.stderr() catch (problem) {
        return 4;
    };
    const duplicate_rejected = duplicate_stdout_rejected(&child) catch (problem) {
        return 5;
    };
    if not duplicate_rejected {
        return 6;
    }
    io.write_all(&input, "hello".bytes()) catch (problem) {
        return 7;
    };
    input.close() catch (problem) {
        return 8;
    };
    const stdout: List<u8> = io.read_to_end(&stdout_pipe, 16) catch (problem) {
        return 9;
    };
    const stderr: List<u8> = io.read_to_end(&stderr_pipe, 16) catch (problem) {
        return 10;
    };
    stdout_pipe.close() catch (problem) {
        return 11;
    };
    stderr_pipe.close() catch (problem) {
        return 12;
    };
    const status = child.wait() catch (problem) {
        return 13;
    };
    if stdout.view() != "hello".bytes() or stderr.view() != "err".bytes() or not status.success {
        return 14;
    }

    var plain = process.command("sh").arg("-c").arg("exit 0").spawn() catch (problem) {
        return 15;
    };
    const unconfigured_rejected = unconfigured_stdin_rejected(&plain) catch (problem) {
        return 16;
    };
    if not unconfigured_rejected {
        return 17;
    }
    const plain_status = plain.wait() catch (problem) {
        return 18;
    };
    if not plain_status.success {
        return 19;
    }
    return check_wait_and_kill();
}

fn duplicate_stdout_rejected(handle: &Process): bool ! ProcessError {
    var unexpected = handle.stdout() catch (problem) {
        return problem == ProcessError.pipe_already_taken;
    };
    try unexpected.close();
    return false;
}

fn unconfigured_stdin_rejected(handle: &Process): bool ! ProcessError {
    var unexpected = handle.stdin() catch (problem) {
        return problem == ProcessError.pipe_not_configured;
    };
    try unexpected.close();
    return false;
}

fn check_wait_and_kill(): i32 {
    var quick = process.command("sh").arg("-c").arg("exit 7").spawn() catch (problem) {
        return 18;
    };
    var queried = false;
    var guard: usize = 0;
    while guard < 1_000_000 {
        const result = quick.try_wait() catch (problem) {
            return 19;
        };
        if result is status {
            if status.success {
                return 20;
            }
            queried = true;
            break;
        }
        guard = guard + 1;
    }
    if not queried {
        return 21;
    }
    const final_status = quick.wait() catch (problem) {
        return 22;
    };
    if final_status.success {
        return 23;
    }

    var victim = process.command("sh").arg("-c").arg("sleep 5").spawn() catch (problem) {
        return 24;
    };
    victim.kill() catch (problem) {
        return 25;
    };
    const killed = victim.wait() catch (problem) {
        return 26;
    };
    if killed.success {
        return 27;
    }

    if true {
        var abandoned = process.command("sh").arg("-c").arg("exit 0").spawn() catch (problem) {
            return 28;
        };
        const ignored = abandoned;
    }
    return 42;
}
