import std.io;
import { IoError } from std.io;

fn run(): i32 ! IoError {
    var output = io.stdout();
    try io.write_all(&output, "stdout byte stream\n".bytes());
    try output.flush();

    var errors = io.stderr();
    try io.write_all(&errors, "stderr byte stream\n".bytes());
    try errors.flush();
    print("print stdout\n");
    println(true);
    eprint("eprint stderr\n");
    eprintln(42);
    return 42;
}

fn main(): i32 {
    return run() catch (code) {
        return 99;
    };
}
