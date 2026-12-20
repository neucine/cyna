const half_tie: f16 = 1.00048828125;
const brain_tie: bf16 = 1.00390625;

fn identity<T>(value: T): T {
    return value;
}

fn half_add(left: f16, right: f16): f16 {
    return left + right;
}

fn brain_add(left: bf16, right: bf16): bf16 {
    return left + right;
}

fn main(): i32 {
    const half = identity<f16>(1.5);
    const brain = identity<bf16>(1.5);
    if (half as~ u16) != 0x3e00 or (brain as~ u16) != 0x3fc0 { return 1; }
    if half_tie != 1.0 or brain_tie != 1.0 { return 2; }
    if half_add(1.0, 0.00048828125) != 1.0 or brain_add(1.0, 0.00390625) != 1.0 { return 3; }
    if half * 2.0 != 3.0 or brain / 2.0 != 0.75 or brain - 0.5 >= brain { return 4; }
    if (half as bf16) != brain or (brain as f16) != half { return 5; }
    const precise: f16 = 1.0009765625;
    const huge: bf16 = 65536.0;
    if not ((precise as? bf16) is none) or not ((huge as? f16) is none) { return 6; }
    const sign: u16 = 0x8000;
    if ((sign as~ f16) as~ u16) != sign or ((sign as~ bf16) as~ u16) != sign { return 7; }
    const tiny: u16 = 1;
    if (half_add(tiny as~ f16, tiny as~ f16) as~ u16) != 2 { return 8; }
    if (brain_add(tiny as~ bf16, tiny as~ bf16) as~ u16) != 2 { return 9; }
    const nan_bits: u16 = 0x7fc1;
    const nan_half = nan_bits as~ f16;
    const nan_brain = nan_bits as~ bf16;
    if nan_half == nan_half or nan_brain == nan_brain { return 10; }
    if not ((nan_half as? f32) is none) or not ((nan_brain as? f64) is none) { return 11; }
    const half_inf: u16 = 0x7c00;
    const brain_inf: u16 = 0x7f80;
    if not (((half_inf as~ f16) as? f64) is none) or not (((brain_inf as~ bf16) as? f32) is none) { return 12; }
    const wide: f64 = 1.5;
    if (((wide as f32) as f16) as f64) != wide or ((wide as bf16) as f32) != 1.5 { return 13; }
    return 0;
}
