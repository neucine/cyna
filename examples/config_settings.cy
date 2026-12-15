import { ConfigError, Schema, Setting, load, refresh } from std.config;
import { getenv, setenv } from std.process;

const workers: Setting<usize> = {
    env_name: "CYNA_CONFIG_EXAMPLE_WORKERS",
    default_value: 4,
};

const fallback: Setting<usize> = {
    env_name: "CYNA_CONFIG_EXAMPLE_FALLBACK",
    default_value: 2,
    invalid_fallback: 1,
};

const tracing: Setting<bool> = {
    env_name: "CYNA_CONFIG_EXAMPLE_TRACING",
    default_value: false,
};

fn schema(builder: &const Schema): void ! ConfigError {
    builder.add(&workers)!;
    builder.add(&fallback)!;
    builder.add(&tracing)!;
    return;
}

fn main(): i32 {
    setenv("CYNA_CONFIG_EXAMPLE_WORKERS", "8") catch (problem) {
        const ignored = problem;
        return 1;
    };
    setenv("CYNA_CONFIG_EXAMPLE_FALLBACK", "invalid") catch (problem) {
        const ignored = problem;
        return 2;
    };
    setenv("CYNA_CONFIG_EXAMPLE_TRACING", "yes") catch (problem) {
        const ignored = problem;
        return 3;
    };

    load(schema) catch (problem) {
        const ignored = problem;
        return 4;
    };
    assert(workers.get() == 8);
    assert(fallback.get() == 1);
    assert(tracing.get());

    setenv("CYNA_CONFIG_EXAMPLE_WORKERS", "9") catch (problem) {
        const ignored = problem;
        return 5;
    };
    workers.set(5);
    assert(workers.get() == 5);
    if getenv("CYNA_CONFIG_EXAMPLE_WORKERS") is process_value {
        assert(process_value == "9");
    }

    refresh(schema) catch (problem) {
        const ignored = problem;
        return 6;
    };
    assert(workers.get() == 9);
    return 0;
}
