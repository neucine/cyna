extern c("sleep") fn c_sleep(seconds: c_uint): c_uint;

fn spin(limit: i32): i32 {
    var count: i32 = 0;
    while count < limit {
        count = count + 1;
    }
    return count;
}

fn main(): i32 {
    const waited = c_sleep(2);
    return spin(200000000) + waited as i32;
}
