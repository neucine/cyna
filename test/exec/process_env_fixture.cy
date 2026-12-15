import { clear_environment, environment, getenv, setenv, unsetenv, ProcessError } from std.process;

fn main(): i32 {
    const initial = environment() catch (problem) {
        return (problem as i32) + 20;
    };

    const initial_count = initial.len();
    if initial_count == 0 {
        return 1;
    }

    setenv("CYNA=INVALID", "value") catch (problem) {
        if problem != ProcessError.invalid_argument {
            return 12;
        }
        const ignored = problem;
    };

    setenv("CYNA_ENV_FIXTURE", "first") catch (problem) {
        return (problem as i32) + 30;
    };
    if getenv("CYNA_ENV_FIXTURE") is value {
        if value != "first" {
            return 2;
        }
    } else {
        return 3;
    }

    setenv("CYNA_ENV_FIXTURE", "second") catch (problem) {
        return (problem as i32) + 40;
    };

    const before_change = environment() catch (problem) {
        return (problem as i32) + 50;
    };
    if before_change.len() != initial_count + 1 {
        return 4;
    }
    var seen = false;
    for pair in before_change {
        if pair.key == "CYNA_ENV_FIXTURE" {
            if pair.value != "second" {
                return 5;
            }
            seen = true;
        }
    }
    if not seen {
        return 6;
    }

    setenv("CYNA_ENV_FIXTURE", "changed") catch (problem) {
        return (problem as i32) + 60;
    };
    if getenv("CYNA_ENV_FIXTURE") is value {
        if value != "changed" {
            return 7;
        }
    } else {
        return 8;
    }
    var snapshot_kept_second = false;
    for pair in before_change {
        if pair.key == "CYNA_ENV_FIXTURE" {
            if pair.value != "second" {
                return 9;
            }
            snapshot_kept_second = true;
        }
    }
    if not snapshot_kept_second {
        return 10;
    }

    unsetenv("CYNA_ENV_FIXTURE") catch (problem) {
        return (problem as i32) + 70;
    };
    if getenv("CYNA_ENV_FIXTURE") is value {
        const ignored = value;
        return 11;
    }

    setenv("CYNA_ENV_FIXTURE", "refreshed") catch (problem) {
        return (problem as i32) + 80;
    };
    if getenv("CYNA_ENV_FIXTURE") is value {
        if value != "refreshed" {
            return 12;
        }
    } else {
        return 13;
    }

    clear_environment() catch (problem) {
        return (problem as i32) + 100;
    };
    const cleared = environment() catch (problem) {
        return (problem as i32) + 110;
    };
    if cleared.len() != 0 {
        return 14;
    }
    if getenv("CYNA_ENV_FIXTURE") is value {
        const ignored = value;
        return 15;
    }
    return 0;
}
