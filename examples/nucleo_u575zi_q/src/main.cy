import { ByteReadReady, UartRead, UartWrite } from std.embedded.hal.uart;
import { OutputPin } from std.embedded.hal.gpio;
import { InputPin } from std.embedded.hal.gpio;
import hal_st_nucleo_u575zi_q.vcp;
import hal_st_nucleo_u575zi_q.led;
import hal_st_nucleo_u575zi_q.button;
import hal_st_nucleo_u575zi_q.spi;
import hal_st_nucleo_u575zi_q.i2c;

export c("cyna_entry") fn cyna_entry(): void {
    var green = led.green() catch (error) {
        return;
    };
    green.set_high() catch (error) {
        return;
    };
    var user_button = button.user() catch (error) {
        return;
    };
    if user_button.is_high() catch (error) {
        return;
    }
    {
        var blue = led.blue() catch (error) {
            return;
        };
        blue.set_high() catch (error) {
            return;
        };
    }
    var uart = vcp.init() catch (error) {
        return;
    };
    const message = "Cyna STM32U575\r\n".bytes();
    var index: usize = 0;
    while index < message.len() {
        uart.write_byte(message[index]) catch (error) {
            return;
        };
        index = index + 1;
    }
    uart.flush() catch (error) {
        return;
    };
    // Echo one byte only when a byte is already waiting.
    if uart.can_read() catch (error) {
        return;
    }
    {
        const byte = uart.read_byte() catch (error) {
            return;
        };
        uart.write_byte(byte) catch (error) {
            return;
        };
    }
}

fn main(): i32 {
    return 0;
}
