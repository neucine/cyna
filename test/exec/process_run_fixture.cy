import std.io;
import std.process;
import { Output, ProcessError, Stdio } from std.process;

fn main(): i32 {
    const status = process.command("sh")
        .arg("-c")
        .arg("cat >/dev/null; exit 7")
        .run("input".bytes()) catch (problem) {
            return 1;
        };
    if status.success {
        return 2;
    }
    if status.code is code {
        if code != 7 {
            return 3;
        }
    } else {
        return 4;
    }

    const default_status = process.command("sh")
        .arg("-c")
        .arg("exit 0")
        .run() catch (problem) {
            return 5;
        };
    if not default_status.success {
        return 6;
    }

    const unexpected_input_status = process.command("sh")
        .arg("-c")
        .arg("exit 0")
        .stdin(Stdio.inherit)
        .run("input".bytes()) catch (problem) {
            if problem == ProcessError.invalid_argument {
                const output = process.command("sh")
                    .arg("-c")
                    .arg("cat; printf err >&2")
                    .run_with_output("hello".bytes(), none) catch (output_problem) {
                        return 7;
                    };
                const stdout = output.stdout_text() catch (text_problem) {
                    return 8;
                };
                const stderr = output.stderr_text() catch (text_problem) {
                    return 9;
                };
                if stdout != "hello" or stderr != "err" or not output.status.success {
                    return 10;
                }
                return check_errors();
            }
            return 11;
        };
    const ignored_input_status = unexpected_input_status;
    return 12;
}

fn check_errors(): i32 {
    const binary = process.command("sh")
        .arg("-c")
        .arg("printf '\\377'")
        .run_with_output() catch (problem) {
            return 13;
        };
    const invalid_utf8_rejected = rejects_invalid_utf8(&binary) catch (problem) {
        return 14;
    };
    if not invalid_utf8_rejected {
        return 15;
    }

    const empty = process.command("sh")
        .arg("-c")
        .arg("exit 0")
        .run_with_output(none, 0) catch (problem) {
            return 16;
        };
    if empty.stdout[..].len() != 0 or empty.stderr[..].len() != 0 {
        return 17;
    }

    const exact = process.command("sh")
        .arg("-c")
        .arg("printf hello")
        .run_with_output(none, 5) catch (problem) {
            return 18;
        };
    if exact.stdout[..] != "hello".bytes() {
        return 19;
    }

    const unexpected_output = process.command("sh")
        .arg("-c")
        .arg("printf hello")
        .stdout(Stdio.inherit)
        .run_with_output() catch (problem) {
            if problem == ProcessError.invalid_argument {
                return check_output_limit();
            }
            return 20;
        };
    const ignored_output = unexpected_output;
    return 21;
}

fn rejects_invalid_utf8(output: &const Output): bool ! ProcessError {
    const text = output.stdout_text() catch (problem) {
        return problem == ProcessError.invalid_utf8;
    };
    const ignored = text;
    return false;
}

fn check_output_limit(): i32 {
    const unexpected_limited = process.command("sh")
        .arg("-c")
        .arg("dd if=/dev/zero bs=1024 count=1 2>/dev/null; sleep 5")
        .run_with_output(none, 16) catch (problem) {
            if problem == ProcessError.output_limit_exceeded {
                return 42;
            }
            return 22;
        };
    const ignored_limited = unexpected_limited;
    return 23;
}
