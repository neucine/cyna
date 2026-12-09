import { Env } from std.process;
import { ConfigError, parse_positive_usize, readonly, runtime, startup } from std.config;

fn main(): i32 {
    put_env("CYNA_CONFIG_FIXTURE_WORKERS", "8");
    var workers = runtime<usize>("CYNA_CONFIG_FIXTURE_WORKERS", 1);
    if workers.get() != 1 {
        return 1;
    }
    const loaded = workers.load_env() catch (problem) {
        return (problem as i32) + 30;
    };
    if not loaded or workers.get() != 8 {
        return 2;
    }

    var missing = runtime<usize>("CYNA_CONFIG_FIXTURE_MISSING", 3);
    const absent = missing.load_env() catch (problem) {
        return (problem as i32) + 40;
    };
    if absent or missing.get() != 3 {
        return 3;
    }

    var flag = runtime<bool>("CYNA_CONFIG_FIXTURE_FLAG", false);
    put_env("CYNA_CONFIG_FIXTURE_FLAG", "yes");
    const flag_loaded = flag.load_env() catch (problem) {
        return 18;
    };
    if not flag_loaded or not flag.get() {
        return 4;
    }

    const frozen = frozen_check();
    if frozen != 0 {
        return frozen;
    }

    const immutable = readonly_check();
    if immutable != 0 {
        return immutable;
    }

    const validated = parser_check();
    if validated != 0 {
        return validated;
    }

    put_env("CYNA_CONFIG_FIXTURE_INVALID", "nope");
    var invalid = runtime<usize>("CYNA_CONFIG_FIXTURE_INVALID", 4);
    const rejected = invalid.load_env() catch (problem) {
        if problem != ConfigError.invalid_value {
            return 5;
        }
        if invalid.get() != 4 {
            return 6;
        }
        return 0;
    };
    const unexpected_parse = rejected;
    return 7;
}

// A frozen startup setting rejects set() with startup_locked.
fn frozen_check(): i32 {
    put_env("CYNA_CONFIG_FIXTURE_LOCKED", "5");
    var locked = startup<usize>("CYNA_CONFIG_FIXTURE_LOCKED", 5);
    const loaded = locked.load_env() catch (problem) {
        return 8;
    };
    if not loaded or locked.get() != 5 {
        return 9;
    }
    locked.freeze();
    locked.set(6) catch (problem) {
        if problem != ConfigError.startup_locked {
            return 10;
        }
        return 0;
    };
    return 11;
}

// A readonly setting loads once; later loads and set() fail.
fn readonly_check(): i32 {
    put_env("CYNA_CONFIG_FIXTURE_TOKEN", "abc");
    var token = readonly<string>("CYNA_CONFIG_FIXTURE_TOKEN", "default");
    const loaded = token.load_env() catch (problem) {
        return 12;
    };
    if not loaded or token.get() != "abc" {
        return 13;
    }
    const again = token.load_env() catch (problem) {
        if problem != ConfigError.readonly {
            return 14;
        }
        token.set("other") catch (set_problem) {
            if set_problem != ConfigError.readonly {
                return 15;
            }
            if token.get() != "abc" {
                return 16;
            }
            return 0;
        };
        return 17;
    };
    const unexpected_reload = again;
    return 18;
}

// load_env_with keeps custom validation on top of FromString.
fn parser_check(): i32 {
    put_env("CYNA_CONFIG_FIXTURE_PORT", "0");
    var port = runtime<usize>("CYNA_CONFIG_FIXTURE_PORT", 8080);
    const rejected = port.load_env_with(parse_positive_usize) catch (problem) {
        if problem != ConfigError.invalid_value {
            return 20;
        }
        if port.get() != 8080 {
            return 21;
        }
        return 0;
    };
    const unexpected_load = rejected;
    return 22;
}

fn put_env(key: string, value: string): void {
    var env = Env.load() catch (problem) {
        return;
    };
    env.set(key, value) catch (problem) {
        return;
    };
    return;
}
