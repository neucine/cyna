//! Typed process-wide configuration with an environment snapshot.

import { Arc } from std.own;

pub enum ConfigError: i32 {
    invalid_value = 0,
    environment,
    duplicate_setting,
}

pub struct Setting<T: FromString & Clone> {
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

    pub fn get_shared(self: &const Setting<T>): Arc<T> {
        var raw_storage: [1]c_ulong = [0];
        const status = lookup(self.identity(), raw_storage[0..].ptr as~ *c_ulong);
        if status == 2 {
            panic("std.config has not been loaded");
        }
        const raw = raw_storage[0];
        if status != 0 or raw == 0 {
            panic("std.config setting is missing from the loaded schema");
        }
        return Arc<T> .from_raw(raw);
    }

    pub fn get(self: &const Setting<T>): T {
        const cached = self.get_shared();
        return cached.borrow().clone();
    }

    pub fn set(self: &const Setting<T>, value: T): void {
        const boxed = Arc<T> .init(value);
        if not replace_value(self.identity(), boxed.raw()) {
            panic("std.config setting has not been loaded");
        }
        return;
    }
}

pub struct Schema {
    token: c_ulong;

    pub fn add<T: FromString & Clone>(self: &const Schema, setting: &const Setting<T>): void ! ConfigError {
        const raw_text = session_env(self.token, setting.env_name);
        const value = resolve_setting<T>(setting, raw_text)!;
        const boxed = Arc<T> .init(value);
        const status = session_stage(self.token, setting.identity(), boxed.raw());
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

fn resolve_setting<T: FromString & Clone>(setting: &const Setting<T>, raw_text: ?string): T ! ConfigError {
    if raw_text is text {
        return T.from_string(text) catch (problem) {
            const ignored = problem;
            if setting.invalid_fallback is fallback {
                return fallback.clone();
            }
            throw ConfigError.invalid_value;
        };
    }
    return setting.default_value.clone();
}

extern c fn session_begin(): c_ulong;
extern c fn session_env(token: c_ulong, key: string): ?string;
extern c fn session_stage(token: c_ulong, key: string, raw: c_ulong): i32;
extern c fn session_commit(token: c_ulong): void;
extern c fn session_abort(token: c_ulong): void;
@concurrency.trusted_extern
extern c fn lookup(key: string, raw: *c_ulong): i32;
@concurrency.trusted_extern
extern c fn replace_value(key: string, raw: c_ulong): bool;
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
