//! STM32U575 GPIO pins with shared input and output contracts.

import std.embedded.mmio;
import { HalError } from std.embedded.hal;
import { InputPin, OutputPin, PinState, StatefulOutputPin, ToggleOutputPin } from std.embedded.hal.gpio;
import .device;

pub enum Port: u8 {
    a = 0,
    b,
    c,
    d,
    e,
    f,
    g,
    h,
}

pub struct Output {
    registers: PortRegisters;
    bit: u32;
}

pub struct Input {
    registers: PortRegisters;
    bit: u32;
}

struct PortRegisters {
    mode: usize;
    input: usize;
    output: usize;
    set_reset: usize;
}

fn port_index(port: Port): u32 {
    return switch port {
        Port.a => 0;
        Port.b => 1;
        Port.c => 2;
        Port.d => 3;
        Port.e => 4;
        Port.f => 5;
        Port.g => 6;
        Port.h => 7;
    };
}

fn enable_port(port: Port): PortRegisters {
    const index = port_index(port);
    device.rcc.rcc_ahb2enr1.set_raw_bits(1 << index);
    return switch port {
        Port.a => PortRegisters {
            mode: device.gpioa.gpio_moder.addr,
            input: device.gpioa.gpio_idr.addr,
            output: device.gpioa.gpio_odr.addr,
            set_reset: device.gpioa.gpio_bsrr.addr
        };
        Port.b => PortRegisters {
            mode: device.gpiob.gpio_moder.addr,
            input: device.gpiob.gpio_idr.addr,
            output: device.gpiob.gpio_odr.addr,
            set_reset: device.gpiob.gpio_bsrr.addr
        };
        Port.c => PortRegisters {
            mode: device.gpioc.gpio_moder.addr,
            input: device.gpioc.gpio_idr.addr,
            output: device.gpioc.gpio_odr.addr,
            set_reset: device.gpioc.gpio_bsrr.addr
        };
        Port.d => PortRegisters {
            mode: device.gpiod.gpio_moder.addr,
            input: device.gpiod.gpio_idr.addr,
            output: device.gpiod.gpio_odr.addr,
            set_reset: device.gpiod.gpio_bsrr.addr
        };
        Port.e => PortRegisters {
            mode: device.gpioe.gpio_moder.addr,
            input: device.gpioe.gpio_idr.addr,
            output: device.gpioe.gpio_odr.addr,
            set_reset: device.gpioe.gpio_bsrr.addr
        };
        Port.f => PortRegisters {
            mode: device.gpiof.gpio_moder.addr,
            input: device.gpiof.gpio_idr.addr,
            output: device.gpiof.gpio_odr.addr,
            set_reset: device.gpiof.gpio_bsrr.addr
        };
        Port.g => PortRegisters {
            mode: device.gpiog.gpio_moder.addr,
            input: device.gpiog.gpio_idr.addr,
            output: device.gpiog.gpio_odr.addr,
            set_reset: device.gpiog.gpio_bsrr.addr
        };
        Port.h => PortRegisters {
            mode: device.gpioh.gpio_moder.addr,
            input: device.gpioh.gpio_idr.addr,
            output: device.gpioh.gpio_odr.addr,
            set_reset: device.gpioh.gpio_bsrr.addr
        };
    };
}

pub fn output(port: Port, pin: u8): Output ! HalError {
    return output_with_initial(port, pin, PinState.low);
}

pub fn output_with_initial(port: Port, pin: u8, initial: PinState): Output ! HalError {
    if pin >= 16 {
        throw HalError.invalid_config;
    }
    const registers = enable_port(port);
    const bit: u32 = 1 << (pin as u32);
    // Set the desired level before changing the pin to output mode.
    const set_or_reset = switch initial {
        PinState.high => bit;
        PinState.low => bit << 16;
    };
    mmio.reg32_wo<u32>(registers.set_reset).write_raw(set_or_reset);
    const mode = mmio.reg32<u32>(registers.mode);
    const shift = (pin as u32) * 2;
    mode.update_raw_bits(3 << shift, 1 << shift);
    return {
        registers: registers,
        bit: bit
    };
}

pub fn input(port: Port, pin: u8): Input ! HalError {
    if pin >= 16 {
        throw HalError.invalid_config;
    }
    const registers = enable_port(port);
    const mode = mmio.reg32<u32>(registers.mode);
    const shift = (pin as u32) * 2;
    mode.clear_raw_bits(3 << shift);
    return {
        registers: registers,
        bit: 1 << (pin as u32)
    };
}

impl Output: OutputPin {
    fn set_high(self: &Output): void ! HalError {
        mmio.reg32_wo<u32>(self.registers.set_reset).write_raw(self.bit);
        return;
    }

    fn set_low(self: &Output): void ! HalError {
        mmio.reg32_wo<u32>(self.registers.set_reset).write_raw(self.bit << 16);
        return;
    }

    fn set_state(self: &Output, state: PinState): void ! HalError {
        switch state {
            PinState.high => {
                self.set_high()!;
            }
            PinState.low => {
                self.set_low()!;
            }
        }
        return;
    }
}

impl Output: StatefulOutputPin {
    fn is_set_high(self: &Output): bool ! HalError {
        return (mmio.reg32_ro<u32>(self.registers.output).read_raw() & self.bit) != 0;
    }

    fn is_set_low(self: &Output): bool ! HalError {
        return not self.is_set_high()!;
    }
}

impl Output: ToggleOutputPin {
    fn toggle(self: &Output): void ! HalError {
        if self.is_set_high()! {
            self.set_low()!;
        } else {
            self.set_high()!;
        }
        return;
    }
}

impl Input: InputPin {
    fn is_high(self: &Input): bool ! HalError {
        return (mmio.reg32_ro<u32>(self.registers.input).read_raw() & self.bit) != 0;
    }

    fn is_low(self: &Input): bool ! HalError {
        return not self.is_high()!;
    }
}
