//! Typed process-wide configuration with an environment snapshot.

pub enum ConfigError: i32 {
    invalid_value = 0,
    environment,
    duplicate_setting,
}

pub union ConfigValue =
bool | i8 | i16 | i32 | i64 | isize |
u8 | u16 | u32 | u64 | usize | f32 | f64 | string;

enum ConfigKind: i32 {
    bool_value = 0,
    i8_value,
    i16_value,
    i32_value,
    i64_value,
    isize_value,
    u8_value,
    u16_value,
    u32_value,
    u64_value,
    usize_value,
    f32_value,
    f64_value,
    string_value,
}

pub struct Setting<T: ConfigValue> {
    pub key: string = "";
    pub env_name: string;
    pub default_value: T;
    pub invalid_fallback: ?T = none;

    fn identity(self: &const Setting<T>): string {
        if self.key.len() > 0 {
            return self.key;
        }
        return self.env_name;
    }

    pub fn get(self: &const Setting<T>): T {
        const key = self.identity();
        if (T == string) {
            const stored = lookup_string(key);
            if stored is value {
                return value;
            }
            panic("std.config setting is missing or has not been loaded");
        }

        var storage: [1]c_ulong = [0];
        const status = lookup_scalar(
            key,
            config_kind<T>(),
            storage[0..].ptr as~ *c_ulong
        );
        if status == 2 {
            panic("std.config has not been loaded");
        }
        if status != 0 {
            panic("std.config setting is missing from the loaded schema");
        }
        unchecked {
            return *(storage[0..].ptr as~ *T);
        }
    }

    pub fn set(self: &const Setting<T>, value: T): void {
        const key = self.identity();
        if (T == string) {
            if not replace_string(key, value) {
                panic("std.config setting has not been loaded");
            }
            return;
        }

        var storage: [1]T = [value];
        if not replace_scalar(
            key,
            config_kind<T>(),
            storage[0..].ptr as~ *c_ulong
        ) {
            panic("std.config setting has not been loaded");
        }
        return;
    }
}

pub struct Schema {
    token: c_ulong;

    pub fn add<T: ConfigValue>(self: &const Schema, setting: &const Setting<T>): void ! ConfigError {
        const raw_text = session_env(self.token, setting.env_name);
        const value = resolve_setting<T>(setting, raw_text)!;
        var status: i32 = 2;
        if (T == string) {
            status = session_stage_string(self.token, setting.identity(), value);
        } else {
            var storage: [1]T = [value];
            status = session_stage_scalar(
                self.token,
                setting.identity(),
                config_kind<T>(),
                storage[0..].ptr as~ *c_ulong
            );
        }
        if status == 1 {
            throw ConfigError.duplicate_setting;
        }
        if status != 0 {
            throw ConfigError.environment;
        }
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
    const schema = Schema {
        token: token
    };
    describe(&schema) catch (problem) {
        session_abort(token);
        throw problem;
    };
    session_commit(token);
    return;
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

fn config_kind<T: ConfigValue>(): i32 {
    if (T == bool) {
        return ConfigKind.bool_value as i32;
    } else if (T == i8) {
        return ConfigKind.i8_value as i32;
    } else if (T == i16) {
        return ConfigKind.i16_value as i32;
    } else if (T == i32) {
        return ConfigKind.i32_value as i32;
    } else if (T == i64) {
        return ConfigKind.i64_value as i32;
    } else if (T == isize) {
        return ConfigKind.isize_value as i32;
    } else if (T == u8) {
        return ConfigKind.u8_value as i32;
    } else if (T == u16) {
        return ConfigKind.u16_value as i32;
    } else if (T == u32) {
        return ConfigKind.u32_value as i32;
    } else if (T == u64) {
        return ConfigKind.u64_value as i32;
    } else if (T == usize) {
        return ConfigKind.usize_value as i32;
    } else if (T == f32) {
        return ConfigKind.f32_value as i32;
    } else if (T == f64) {
        return ConfigKind.f64_value as i32;
    } else if (T == string) {
        return ConfigKind.string_value as i32;
    } else {
        compile_error("std.config supports only ConfigValue types");
    }
}

extern c fn session_begin(): c_ulong;
extern c fn session_env(token: c_ulong, key: string): ?string;
extern c fn session_stage_scalar(token: c_ulong, key: string, kind: i32, raw: *c_ulong): i32;
extern c fn session_stage_string(token: c_ulong, key: string, value: string): i32;
extern c fn session_commit(token: c_ulong): void;
extern c fn session_abort(token: c_ulong): void;
@concurrency.trusted_extern
extern c fn lookup_scalar(key: string, kind: i32, out: *c_ulong): i32;
@concurrency.trusted_extern
extern c fn lookup_string(key: string): ?string;
@concurrency.trusted_extern
extern c fn replace_scalar(key: string, kind: i32, raw: *c_ulong): bool;
@concurrency.trusted_extern
extern c fn replace_string(key: string, value: string): bool;
@concurrency.trusted_extern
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
