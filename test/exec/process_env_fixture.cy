import { Env, ProcessError } from std.process;

fn main(): i32 {
    var env = Env.load() catch (problem) {
        return (problem as i32) + 20;
    };

    const initial_count = env[..].len();
    if initial_count == 0 {
        return 1;
    }

    env.set("CYNA=INVALID", "value") catch (problem) {
        if problem != ProcessError.invalid_argument {
            return 12;
        }
        const ignored = problem;
    };

    env.set("CYNA_ENV_FIXTURE", "first") catch (problem) {
        return (problem as i32) + 30;
    };
    if env["CYNA_ENV_FIXTURE"] is value {
        if value != "first" {
            return 2;
        }
    } else {
        return 3;
    }

    env.set("CYNA_ENV_FIXTURE", "second") catch (problem) {
        return (problem as i32) + 40;
    };

    var seen = false;
    for pair in env {
        if pair.key == "CYNA_ENV_FIXTURE" {
            if pair.value != "second" {
                return 4;
            }
            seen = true;
        }
    }
    if not seen {
        return 5;
    }

    if env[..].len() != initial_count + 1 {
        return 6;
    }

    env.unset("CYNA_ENV_FIXTURE") catch (problem) {
        return (problem as i32) + 70;
    };
    if env["CYNA_ENV_FIXTURE"] is value {
        const ignored = value;
        return 7;
    }

    env.set("CYNA_ENV_FIXTURE", "refreshed") catch (problem) {
        return (problem as i32) + 80;
    };
    env.refresh() catch (problem) {
        return (problem as i32) + 90;
    };
    if env["CYNA_ENV_FIXTURE"] is value {
        if value != "refreshed" {
            return 8;
        }
    } else {
        return 9;
    }

    env.clear() catch (problem) {
        return (problem as i32) + 100;
    };
    if env[..].len() != 0 {
        return 10;
    }
    if env["CYNA_ENV_FIXTURE"] is value {
        const ignored = value;
        return 11;
    }
    return 0;
}
