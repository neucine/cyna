//! Typed runtime configuration and environment-backed values.

import { Env } from std.process;

pub enum ConfigError: i32 {
    invalid_value = 0,
    startup_locked,
    readonly,
    environment,
}

pub enum Mutability: i32 {
    startup = 0,
    runtime,
    readonly,
}

// A setting owns its value and loads its environment text through the subject
// type's FromString. Applications group settings in an ordinary struct.
pub struct Setting<T: FromString> {
    value: T;
    env_name: string;
    mutability: Mutability;
    locked: bool;

    pub fn get(self: &const Setting<T>): T {
        return self.value;
    }

    pub fn set(self: &Setting<T>, value: T): void ! ConfigError {
        if self.mutability == Mutability.readonly {
            throw ConfigError.readonly;
        }
        if self.mutability == Mutability.startup and self.locked {
            throw ConfigError.startup_locked;
        }
        self.value = value;
    }

    pub fn load_env(self: &Setting<T>): bool ! ConfigError {
        if self.mutability == Mutability.startup and self.locked {
            throw ConfigError.startup_locked;
        }
        if self.mutability == Mutability.readonly and self.locked {
            throw ConfigError.readonly;
        }
        const env = Env.load() catch (problem) {
            const ignored = problem;
            throw ConfigError.environment;
        };
        const raw = env[self.env_name];
        if raw is none {
            return false;
        }
        const parsed = T.from_string(raw) catch (problem) {
            const ignored = problem;
            throw ConfigError.invalid_value;
        };
        // The first load populates a readonly value; later loads and set() fail.
        self.value = parsed;
        if self.mutability == Mutability.readonly {
            self.locked = true;
        }
        return true;
    }

    // Load with a parser that adds checks on top of T.from_string, such as a
    // positive-number rule. The parser error is returned unchanged.
    pub fn load_env_with(self: &Setting<T>, parser: fn (string): T ! ConfigError): bool ! ConfigError {
        if self.mutability == Mutability.startup and self.locked {
            throw ConfigError.startup_locked;
        }
        if self.mutability == Mutability.readonly and self.locked {
            throw ConfigError.readonly;
        }
        const env = Env.load() catch (problem) {
            const ignored = problem;
            throw ConfigError.environment;
        };
        const raw = env[self.env_name];
        if raw is none {
            return false;
        }
        const parsed = parser(raw)!;
        // The first load populates a readonly value; later loads and set() fail.
        self.value = parsed;
        if self.mutability == Mutability.readonly {
            self.locked = true;
        }
        return true;
    }

    pub fn freeze(self: &Setting<T>): void {
        if self.mutability == Mutability.startup {
            self.locked = true;
        }
    }
}

pub fn startup<T: FromString>(env_name: string, default_value: T): Setting<T> {
    return Setting<T> {
        value: default_value,
        env_name: env_name,
        mutability: Mutability.startup,
        locked: false
    };
}

pub fn runtime<T: FromString>(env_name: string, default_value: T): Setting<T> {
    return Setting<T> {
        value: default_value,
        env_name: env_name,
        mutability: Mutability.runtime,
        locked: false
    };
}

pub fn readonly<T: FromString>(env_name: string, default_value: T): Setting<T> {
    return Setting<T> {
        value: default_value,
        env_name: env_name,
        mutability: Mutability.readonly,
        locked: false
    };
}

// Validation parsers for load_env_with. Plain conversion now lives in
// FromString, so these only add the extra rule.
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
