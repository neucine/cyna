//! Hardware connections fixed on the K26 system-on-module.

// SD0 is wired to on-module eMMC. One PS SPI controller is reserved
// for the on-module TPM; its instance must come from the board design.
pub const emmc_controller: u8 = 0;

// These MIO banks are powered at 1.8 V by the module.
pub const mio_voltage_mv: u32 = 1800;
