//! Generic text parsing through the `FromString` protocol.

pub fn parse<T: FromString>(text: string): T ! T.Error {
    return T.from_string(text);
}
