import { ConfigError, Schema, Setting, get as raw_get, load, refresh } from std.config;
import { getenv, setenv } from std.process;

const workers: Setting<usize> = {
    env_name: "CYNA_CONFIG_FIXTURE_WORKERS",
    default_value: 1,
};

const missing: Setting<usize> = {
    env_name: "CYNA_CONFIG_FIXTURE_MISSING",
    default_value: 3,
};

const fallback: Setting<usize> = {
    env_name: "CYNA_CONFIG_FIXTURE_FALLBACK",
    default_value: 4,
    invalid_fallback: 7,
};

const text: Setting<string> = {
    env_name: "CYNA_CONFIG_FIXTURE_TEXT",
    default_value: "default",
};

const flag: Setting<bool> = {
    env_name: "CYNA_CONFIG_FIXTURE_FLAG",
    default_value: false,
};

const timeout_seconds: Setting<usize> = {
    key: "timeout_seconds",
    env_name: "CYNA_CONFIG_FIXTURE_TIMEOUT",
    default_value: 10,
};

const timeout_millis: Setting<usize> = {
    key: "timeout_millis",
    env_name: "CYNA_CONFIG_FIXTURE_TIMEOUT",
    default_value: 10000,
};

const duplicate_workers: Setting<usize> = {
    key: "CYNA_CONFIG_FIXTURE_WORKERS",
    env_name: "CYNA_CONFIG_FIXTURE_WORKERS",
    default_value: 2,
};

fn main(): i32 {
    if not put_env("CYNA_CONFIG_FIXTURE_WORKERS", "8") {
        return 1;
    }
    if not put_env("CYNA_CONFIG_FIXTURE_FALLBACK", "invalid") {
        return 2;
    }
    if not put_env("CYNA_CONFIG_FIXTURE_TEXT", "hello") {
        return 3;
    }
    if not put_env("CYNA_CONFIG_FIXTURE_FLAG", "yes") {
        return 4;
    }
    if not put_env("CYNA_CONFIG_FIXTURE_TIMEOUT", "4") {
        return 5;
    }

    load(schema) catch (problem) {
        return failure_code(problem, 20);
    };

    if workers.get() != 8 or missing.get() != 3 or fallback.get() != 7 {
        return 6;
    }
    if text.get() != "hello" or not flag.get() {
        return 7;
    }
    if timeout_seconds.get() != 4 or timeout_millis.get() != 4 {
        return 8;
    }
    if raw_get("CYNA_CONFIG_FIXTURE_WORKERS") is stored {
        if stored != "8" {
            return 9;
        }
    } else {
        return 10;
    }

    set_timeout_value(6);
    if timeout_seconds.get() != 6 or timeout_millis.get() != 4 {
        return 11;
    }

    if not put_env("CYNA_CONFIG_FIXTURE_WORKERS", "9") {
        return 12;
    }
    workers.set(5);
    if workers.get() != 5 {
        return 13;
    }
    if getenv("CYNA_CONFIG_FIXTURE_WORKERS") is process_value {
        if process_value != "9" {
            return 14;
        }
    } else {
        return 15;
    }
    if raw_get("CYNA_CONFIG_FIXTURE_WORKERS") is cached {
        if cached != "8" {
            return 16;
        }
    } else {
        return 17;
    }

    if not put_env("CYNA_CONFIG_FIXTURE_FALLBACK", "12") {
        return 18;
    }
    refresh(schema) catch (problem) {
        return failure_code(problem, 30);
    };
    if workers.get() != 9 or fallback.get() != 12 {
        return 19;
    }
    if timeout_seconds.get() != 4 or timeout_millis.get() != 4 {
        return 20;
    }

    if not put_env("CYNA_CONFIG_FIXTURE_TEXT", "changed") {
        return 21;
    }
    if not put_env("CYNA_CONFIG_FIXTURE_WORKERS", "invalid") {
        return 22;
    }
    refresh(schema) catch (problem) {
        if problem != ConfigError.invalid_value {
            return failure_code(problem, 40);
        }
        if workers.get() != 9 or fallback.get() != 12 or text.get() != "hello" {
            return 23;
        }
        if raw_get("CYNA_CONFIG_FIXTURE_WORKERS") is retained {
            if retained != "9" {
                return 24;
            }
        } else {
            return 25;
        }
        if not put_env("CYNA_CONFIG_FIXTURE_WORKERS", "9") {
            return 26;
        }
        return duplicate_check();
    };
    return 27;
}

fn schema(builder: &const Schema): void ! ConfigError {
    builder.add(&workers)!;
    builder.add(&missing)!;
    builder.add(&fallback)!;
    builder.add(&text)!;
    builder.add(&flag)!;
    builder.add(&timeout_seconds)!;
    builder.add(&timeout_millis)!;
    return;
}

fn duplicate_schema(builder: &const Schema): void ! ConfigError {
    builder.add(&workers)!;
    builder.add(&duplicate_workers)!;
    return;
}

fn duplicate_check(): i32 {
    refresh(duplicate_schema) catch (problem) {
        if problem != ConfigError.duplicate_setting {
            return failure_code(problem, 50);
        }
        if workers.get() != 9 {
            return 28;
        }
        return 0;
    };
    return 29;
}

fn set_timeout_value(value: usize): void {
    timeout_seconds.set(value);
    return;
}

fn failure_code(problem: ConfigError, base: i32): i32 {
    return base + (problem as i32);
}

fn put_env(key: string, value: string): bool {
    setenv(key, value) catch (problem) {
        const ignored = problem;
        return false;
    };
    return true;
}
