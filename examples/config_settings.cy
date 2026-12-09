import { Setting, startup, runtime, readonly, parse_positive_usize, ConfigError } from std.config;
import { Env } from std.process;

fn main(): i32 {
    var env = Env.load() catch (code) {
        assert(false);
        return 1;
    };
    env.set("CYNA_CONFIG_TEST_THREADS", "4") catch (code) {
        assert(false);
        return 1;
    };
    env.set("CYNA_CONFIG_TEST_TRACING", "yes") catch (code) {
        assert(false);
        return 1;
    };
    env.set("CYNA_CONFIG_TEST_SECRET", "s3cr3t") catch (code) {
        assert(false);
        return 1;
    };
    env.set("CYNA_CONFIG_TEST_PORT", "0") catch (code) {
        assert(false);
        return 1;
    };

    var threads = startup<usize>("CYNA_CONFIG_TEST_THREADS", 1);
    var tracing = runtime<bool>("CYNA_CONFIG_TEST_TRACING", false);
    var pattern = startup<string>("CYNA_CONFIG_TEST_PATTERN", "abc");
    var secret = readonly<string>("CYNA_CONFIG_TEST_SECRET", "unset");
    var port = runtime<usize>("CYNA_CONFIG_TEST_PORT", 8080);
    assert(threads.get() == 1);
    assert(tracing.get() == false);
    assert(pattern.get() == "abc");
    assert(secret.get() == "unset");

    const absent = pattern.load_env() catch (code) {
        assert(false);
        return 1;
    };
    assert(not absent);
    assert(pattern.get() == "abc");

    const loaded_threads = threads.load_env() catch (code) {
        assert(false);
        return 1;
    };
    const loaded_tracing = tracing.load_env() catch (code) {
        assert(false);
        return 1;
    };
    const loaded_secret = secret.load_env() catch (code) {
        assert(false);
        return 1;
    };
    assert(loaded_threads);
    assert(loaded_tracing);
    assert(loaded_secret);
    assert(threads.get() == 4);
    assert(tracing.get() == true);
    assert(secret.get() == "s3cr3t");

    const invalid = port.load_env_with(parse_positive_usize) catch (code) {
        assert(code == ConfigError.invalid_value);
        assert(port.get() == 8080);
        return reject_after_freeze(&threads, &secret);
    };
    const applied = invalid;
    assert(applied);
    assert(port.get() == 8080);
    return reject_after_freeze(&threads, &secret);
}

fn reject_after_freeze(threads: &Setting<usize>, secret: &Setting<string>): i32 {
    threads.freeze();
    threads.set(8) catch (code) {
        assert(code == ConfigError.startup_locked);
        return reject_readonly(secret);
    };
    assert(false);
    return 1;
}

fn reject_readonly(secret: &Setting<string>): i32 {
    secret.set("other") catch (code) {
        assert(code == ConfigError.readonly);
        assert(secret.get() == "s3cr3t");
        return 0;
    };
    assert(false);
    return 1;
}
