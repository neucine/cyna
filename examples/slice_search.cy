import std.slice;

fn main(): i32 {
    const data = "cyna runtime".bytes();
    const found = slice.index_of(data, "runtime".bytes());
    const missing = slice.index_of(data, "system".bytes());
    const empty = slice.index_of(data, "".bytes());

    if found != none and missing == none and empty != none {
        if slice.contains(data, "na".bytes()) and not slice.contains(data, "zz".bytes()) {
            if slice.starts_with(data, "cy".bytes()) and slice.ends_with(data, "time".bytes()) {
                return 42;
            }
        }
    }

    return 1;
}
