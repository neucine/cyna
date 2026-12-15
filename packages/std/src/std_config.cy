//! Typed process-wide configuration stored directly in schema settings.

var active_generation: u64 = 1;
var next_generation_counter: u64 = 1;

pub enum ConfigError: i32 {
    invalid_value = 0,
    environment,
    duplicate_setting,
}

pub union ConfigValue =
bool | i8 | i16 | i32 | i64 | isize |
u8 | u16 | u32 | u64 | usize | f32 | f64 | string;

pub struct Setting<T: ConfigValue> {
    pub key: string = "";
    pub env_name: string;
    pub default_value: T;
    pub invalid_fallback: ?T = none;
    /// Runtime-owned committed value. Do not assign this field directly.
    pub value: ?T = none;
    /// Runtime-owned generation for `value`. Do not assign this field directly.
    pub value_generation: u64 = 0;
    /// Runtime-owned staged value. Do not assign this field directly.
    pub pending: ?T = none;
    /// Runtime-owned generation for `pending`. Do not assign this field directly.
    pub pending_generation: u64 = 0;

    fn identity(self: &const Setting<T>): string {
        if self.key.len() > 0 {
            return self.key;
        }
        return self.env_name;
    }

    pub fn get(self: &const Setting<T>): T {
        if self.pending_generation == active_generation {
            if self.pending is value {
                return value;
            }
        }
        if self.value_generation == active_generation {
            if self.value is value {
                return value;
            }
        }
        panic("std.config setting is missing or has not been loaded");
    }

    pub fn set(self: &Setting<T>, value: T): void {
        if self.pending_generation == active_generation {
            self.pending = value;
            return;
        }
        if self.value_generation == active_generation {
            self.value = value;
            return;
        }
        panic("std.config setting has not been loaded");
    }

    fn stage(self: &Setting<T>, value: T, generation: u64): void {
        if self.pending_generation == active_generation {
            if self.pending is current {
                self.value = current;
                self.value_generation = active_generation;
            }
        } else if self.value_generation != active_generation {
            self.value = none;
            self.value_generation = 0;
        }
        self.pending = value;
        self.pending_generation = generation;
        return;
    }
}

pub struct Schema {
    token: c_ulong;
    generation: u64;

    pub fn add<T: ConfigValue>(self: &const Schema, setting: &Setting<T>): void ! ConfigError {
        const raw_text = session_env(self.token, setting.env_name);
        const value = resolve_setting<T>(setting, raw_text)!;
        const status = session_claim(self.token, setting.identity());
        if status == 1 {
            throw ConfigError.duplicate_setting;
        }
        if status != 0 {
            throw ConfigError.environment;
        }
        setting.stage(value, self.generation);
        return;
    }
}

pub fn load(describe: fn (&const Schema): void ! ConfigError): void ! ConfigError {
    return apply_schema(describe);
}

pub fn refresh(describe: fn (&const Schema): void ! ConfigError): void ! ConfigError {
    return apply_schema(describe);
}

pub fn get(key: string): ?string {
    return raw_get(key);
}

fn apply_schema(describe: fn (&const Schema): void ! ConfigError): void ! ConfigError {
    const token = session_begin();
    if token == 0 {
        throw ConfigError.environment;
    }
    const generation = next_generation();
    const schema = Schema {
        token: token,
        generation: generation
    };
    describe(&schema) catch (problem) {
        session_abort(token);
        throw problem;
    };
    session_commit(token);
    active_generation = generation;
    return;
}

fn next_generation(): u64 {
    next_generation_counter = next_generation_counter +% 1;
    if next_generation_counter == 0 {
        next_generation_counter = 1;
    }
    return next_generation_counter;
}

fn resolve_setting<T: ConfigValue>(setting: &const Setting<T>, raw_text: ?string): T ! ConfigError {
    if raw_text is text {
        return parse_config_value<T>(text) catch (problem) {
            const ignored = problem;
            if setting.invalid_fallback is fallback {
                return fallback;
            }
            throw ConfigError.invalid_value;
        };
    }
    return setting.default_value;
}

fn parse_config_value<T: ConfigValue>(text: string): T ! ConfigError {
    if (T == bool) {
        return bool::FromString.from_string(text) catch (problem) {
            const ignored = problem;
            throw ConfigError.invalid_value;
        };
    } else if (T == i8) {
        return i8::FromString.from_string(text) catch (problem) {
            const ignored = problem;
            throw ConfigError.invalid_value;
        };
    } else if (T == i16) {
        return i16::FromString.from_string(text) catch (problem) {
            const ignored = problem;
            throw ConfigError.invalid_value;
        };
    } else if (T == i32) {
        return i32::FromString.from_string(text) catch (problem) {
            const ignored = problem;
            throw ConfigError.invalid_value;
        };
    } else if (T == i64) {
        return i64::FromString.from_string(text) catch (problem) {
            const ignored = problem;
            throw ConfigError.invalid_value;
        };
    } else if (T == isize) {
        return isize::FromString.from_string(text) catch (problem) {
            const ignored = problem;
            throw ConfigError.invalid_value;
        };
    } else if (T == u8) {
        return u8::FromString.from_string(text) catch (problem) {
            const ignored = problem;
            throw ConfigError.invalid_value;
        };
    } else if (T == u16) {
        return u16::FromString.from_string(text) catch (problem) {
            const ignored = problem;
            throw ConfigError.invalid_value;
        };
    } else if (T == u32) {
        return u32::FromString.from_string(text) catch (problem) {
            const ignored = problem;
            throw ConfigError.invalid_value;
        };
    } else if (T == u64) {
        return u64::FromString.from_string(text) catch (problem) {
            const ignored = problem;
            throw ConfigError.invalid_value;
        };
    } else if (T == usize) {
        return usize::FromString.from_string(text) catch (problem) {
            const ignored = problem;
            throw ConfigError.invalid_value;
        };
    } else if (T == f32) {
        return f32::FromString.from_string(text) catch (problem) {
            const ignored = problem;
            throw ConfigError.invalid_value;
        };
    } else if (T == f64) {
        return f64::FromString.from_string(text) catch (problem) {
            const ignored = problem;
            throw ConfigError.invalid_value;
        };
    } else if (T == string) {
        return text;
    } else {
        compile_error("std.config supports only ConfigValue types");
    }
}

extern c fn session_begin(): c_ulong;
extern c fn session_env(token: c_ulong, key: string): ?string;
extern c fn session_claim(token: c_ulong, key: string): i32;
extern c fn session_commit(token: c_ulong): void;
extern c fn session_abort(token: c_ulong): void;
extern c fn raw_get(key: string): ?string;

pub fn parse_positive_usize(raw: string): usize ! ConfigError {
    const bytes = raw.bytes();
    if bytes.len() == 0 {
        throw ConfigError.invalid_value;
    }
    var value: usize = 0;
    const max_value: usize = 18446744073709551615;
    for byte in bytes {
        if byte < 48 or byte > 57 {
            throw ConfigError.invalid_value;
        }
        const digit: usize = (byte - 48) as usize;
        if value > (max_value - digit) / 10 {
            throw ConfigError.invalid_value;
        }
        value = value * 10 + digit;
    }
    if value == 0 {
        throw ConfigError.invalid_value;
    }
    return value;
}

pub fn parse_non_empty_string(raw: string): string ! ConfigError {
    if raw.len() == 0 {
        throw ConfigError.invalid_value;
    }
    return raw;
}
