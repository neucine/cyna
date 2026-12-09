//! Assertions and failure helpers for inline tests.

pub enum TestError {
    failed = 0,
}

pub fn fail(): void ! TestError {
    throw TestError.failed;
}

pub fn expect(value: bool): void ! TestError {
    if value {
        return;
    }
    fail()!;
    return;
}

pub fn expect_eq<T>(actual: T, expected: T): void ! TestError {
    expect(actual == expected)!;
    return;
}
