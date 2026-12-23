# Memory maps

The Feather is an **ESP32-S2**. The STEMMA QT board on this project is an **LSM6DSOX**. The S2 CPU map below is the chip this firmware actually programs. The classic ESP32 map is included because QEMU `-machine esp32` is that chip, and its peripheral addresses do not match the S2.

Diagrams are stacked address windows, high end of each band labeled, lowest address at the bottom. They are **not to scale**. Gray-style reserved gaps are left in so the column stays continuous, like the TRM figure.

Sources: ESP32-S2 TRM v1.3 tables 3.3-1, 3.3-2, 3.3-5; ESP32 TRM address mapping; LSM6DSOX datasheet DS12814 table 21.

---

## ESP32-S2 — CPU address map

The LX7 is Harvard: addresses below `0x4000_0000` go on the **data bus**, `0x4000_0000`–`0x4FFF_FFFF` on the **instruction bus**. From `0x5000_0000` both buses share the space. Instruction-bus data loads must be 32-bit aligned.

Internal SRAM and ROM appear twice: once on the data bus (byte loads allowed) and once on the instruction bus (fetch / word loads). Same cells, two windows.

```
0xFFFF_FFFF ┌────────────────────────────────────────┐
            │ Reserved                               │
0x6180_4000 ├────────────────────────────────────────┤
0x6180_3FFF │ Peripherals  (16 KB, PeriBus2)         │◄── data + instruction
0x6180_0000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x600C_0000 ├────────────────────────────────────────┤
0x600B_FFFF │ Peripherals  (768 KB, PeriBus2)        │◄── data + instruction
0x6000_0000 ├────────────────────────────────────────┤     base 0x6000_0000
            │ Reserved                               │
0x5000_2000 ├────────────────────────────────────────┤
0x5000_1FFF │ RTC SLOW memory          8 KB          │◄── data + instruction
0x5000_0000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x4080_0000 ├────────────────────────────────────────┤
0x407F_FFFF │ External memory via ICache   7.5 MB    │◄── instruction bus
0x4008_0000 ├────────────────────────────────────────┤     (flash / PSRAM)
            │ Reserved                               │
0x4007_2000 ├────────────────────────────────────────┤
0x4007_1FFF │                                        │
            │ Internal memory            456 KB      │◄── instruction bus
            │   RTC FAST  8 KB                       │
            │   SRAM1   288 KB                       │
            │   SRAM0    32 KB                       │
            │   ROM1     64 KB                       │
            │   ROM0     64 KB                       │
0x4000_0000 ├────────────────────────────────────────┤
0x3FFF_FFFF │                                        │
            │ Internal memory            392 KB      │◄── data bus
            │   SRAM1   288 KB                       │
            │   SRAM0    32 KB                       │
            │   ROM1     64 KB   (data window)       │
            │   RTC FAST  8 KB                       │
0x3FF9_E000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x3FF8_0000 ├────────────────────────────────────────┤
0x3FF7_FFFF │ External memory via DCache  10.5 MB    │◄── data bus
0x3F50_0000 ├────────────────────────────────────────┤     (PSRAM, or flash RO)
0x3F4F_FFFF │ Peripherals                 1 MB       │◄── data bus  PeriBus1
0x3F40_0000 ├────────────────────────────────────────┤     base 0x3F40_0000
0x3F3F_FFFF │ External memory via ICache   4 MB      │◄── data bus (flash RO)
0x3F00_0000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x0000_0000 └────────────────────────────────────────┘
```

### Internal memory, both windows

Same SRAM, two CPU views. `hw/esp32s2.ld` puts `.text` at IRAM `0x4002_2000` and the stack in DRAM at `0x3FFE_0000`. That pair is the dual map: `IRAM 0x4002_0000` is the same SRAM as `DRAM 0x3FFB_0000`.

```
  instruction bus (word loads / fetch)          data bus (byte / half / word)

0x4007_1FFF ┌─────────────────────────┐   0x3FF9_FFFF ┌─────────────────────────┐
            │ RTC FAST          8 KB  │               │ RTC FAST          8 KB  │
0x4007_0000 ├─────────────────────────┤   0x3FF9_E000 └─────────────────────────┘
0x4006_FFFF │ Internal SRAM1  288 KB  │   0x3FFF_FFFF ┌─────────────────────────┐
            │                         │               │ Internal SRAM1  288 KB  │
            │  stack in this firmware │               │  stack 0x3FFE_0000      │
0x4002_8000 ├─────────────────────────┤   0x3FFB_8000 ├─────────────────────────┤
0x4002_7FFF │ Internal SRAM0   32 KB  │               │ Internal SRAM0   32 KB  │
0x4002_0000 ├─────────────────────────┤   0x3FFB_0000 ├─────────────────────────┤
0x4001_FFFF │ Internal ROM1    64 KB  │               │ Internal ROM1    64 KB  │
0x4001_0000 ├─────────────────────────┤   0x3FFA_0000 └─────────────────────────┘
0x4000_FFFF │ Internal ROM0    64 KB  │
0x4000_0000 └─────────────────────────┘               RTC SLOW is only at
                                                      0x5000_0000 (both buses)
```

SRAM0 can be partly taken as cache (8 / 16 / 24 / 32 KB). SRAM1 is eighteen 16 KB blocks; one block can become trace memory. This firmware stays in SRAM1 and does not enable cache.

### PeriBus1 — peripherals this repo touches

Absolute address = `0x3F40_0000` + offset. FIFO registers (UART FIFO, I2C data FIFO) must be read on PeriBus2 (`0x6000_0000` + the same offset). PeriBus1 can speculatively read and is not safe for FIFOs.

```
0x3F4F_FFFF ┌────────────────────────────────────────┐
            │ Reserved                               │
0x3F4D_0000 ├────────────────────────────────────────┤
0x3F4C_FFFF │ Dedicated GPIO                         │
0x3F4C_F000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x3F4C_4000 ├────────────────────────────────────────┤
            │ Copy DMA                               │
0x3F4C_3000 ├────────────────────────────────────────┤
            │ Interrupt matrix                       │
0x3F4C_2000 ├────────────────────────────────────────┤
            │ PMS                                    │
0x3F4C_1000 ├────────────────────────────────────────┤
            │ System registers                       │
0x3F4C_0000 ├────────────────────────────────────────┤
            │ USB core                               │
0x3F48_0000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x3F44_1000 ├────────────────────────────────────────┤
            │ ADC                                    │
0x3F44_0000 ├────────────────────────────────────────┤
            │ Crypto DMA / HMAC / DS / RSA / SHA/AES │  0x3F43_A000–0x3F43_FFFF
0x3F43_A000 ├────────────────────────────────────────┤
            │ USB wrap                               │
0x3F43_9000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x3F42_C000 ├────────────────────────────────────────┤
            │ TWAI                                   │
0x3F42_B000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x3F42_8000 ├────────────────────────────────────────┤
            │ I2C1                                   │  STEMMA is I2C0, not I2C1
0x3F42_7000 ├────────────────────────────────────────┤
            │ SYSCON                                 │
0x3F42_6000 ├────────────────────────────────────────┤
            │ SPI3                                   │
0x3F42_5000 ├────────────────────────────────────────┤
            │ SPI2                          ← TFT    │  GP-SPI if hardware SPI is used
0x3F42_4000 ├────────────────────────────────────────┤
            │ System timer                           │
0x3F42_3000 ├────────────────────────────────────────┤
            │ RTC SLOW (peripheral window)           │
0x3F42_1000 ├────────────────────────────────────────┤
            │ Timer group 1                 ← start.S│  0x3F42_0000
0x3F42_0000 ├────────────────────────────────────────┤
            │ Timer group 0                 ← start.S│  0x3F41_F000
0x3F41_F000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x3F41_B000 ├────────────────────────────────────────┤
            │ eFuse                                  │
0x3F41_A000 ├────────────────────────────────────────┤
            │ LED PWM                                │
0x3F41_9000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x3F41_8000 ├────────────────────────────────────────┤
            │ PCNT                                   │
0x3F41_7000 ├────────────────────────────────────────┤
            │ RMT                                    │
0x3F41_6000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x3F41_5000 ├────────────────────────────────────────┤
            │ UHCI0                                  │
0x3F41_4000 ├────────────────────────────────────────┤
            │ I2C0                          ← STEMMA │  0x3F41_3000
0x3F41_3000 ├────────────────────────────────────────┤     FIFO read: use 0x6001_301C
            │ Reserved                               │
0x3F41_1000 ├────────────────────────────────────────┤
            │ UART1                                  │
0x3F41_0000 ├────────────────────────────────────────┤
            │ I2S0                                   │
0x3F40_F000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x3F40_A000 ├────────────────────────────────────────┤
            │ IO_MUX                        ← gpio.S │  0x3F40_9000
0x3F40_9000 ├────────────────────────────────────────┤     LED pin mux 0x3F40_9038
            │ RTC                          ← start.S │  0x3F40_8000  watchdogs
0x3F40_8000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x3F40_5000 ├────────────────────────────────────────┤
            │ GPIO                         ← gpio.S  │  0x3F40_4000
0x3F40_4000 ├────────────────────────────────────────┤
            │ SPI0                                   │  flash
0x3F40_3000 ├────────────────────────────────────────┤
            │ SPI1                                   │  flash
0x3F40_2000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x3F40_1000 ├────────────────────────────────────────┤
            │ UART0                                  │  FIFO at 0x3F40_0000
0x3F40_0000 └────────────────────────────────────────┘     read FIFO on PeriBus2
```

This firmware today: RTC, TIMG0/1, IO_MUX, GPIO. STEMMA traffic is I2C0 at `0x3F41_3000` on the real S2.

---

## Classic ESP32 — CPU address map (QEMU)

QEMU cannot boot the S2 image. `-machine esp32` is the original dual-core ESP32. GPIO, UART, and I2C sit at different bases. I2C0 on that machine is `0x3FF5_3000`. UART0 is `0x3FF4_0000`. The S2 I2C block at `0x3F41_3000` is not decoded.

```
0xFFFF_FFFF ┌────────────────────────────────────────┐
            │ Reserved                               │
0x5000_2000 ├────────────────────────────────────────┤
0x5000_1FFF │ RTC SLOW memory          8 KB          │◄── data + instruction
0x5000_0000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x40C0_0000 ├────────────────────────────────────────┤
0x40BF_FFFF │ External memory via cache              │◄── instruction bus
0x400C_2000 ├────────────────────────────────────────┤
0x400C_1FFF │                                        │
            │ Embedded memory            776 KB      │◄── instruction bus
            │   RTC FAST   8 KB   0x400C_0000        │
            │   SRAM1    128 KB   0x400A_0000        │
            │   SRAM0    192 KB   0x4007_0000        │
            │   ROM0     384 KB   0x4000_0000        │
0x4000_0000 ├────────────────────────────────────────┤
0x3FFF_FFFF │                                        │
            │ Embedded memory            512 KB      │◄── data bus
            │   SRAM1    128 KB   0x3FFE_0000        │
            │   SRAM2    200 KB   0x3FFA_E000        │
            │   ROM1      64 KB   0x3FF9_0000        │
            │   RTC FAST   8 KB   0x3FF8_0000        │
0x3FF8_0000 ├────────────────────────────────────────┤
0x3FF7_FFFF │ Peripherals                512 KB      │◄── data bus
0x3FF0_0000 ├────────────────────────────────────────┤     UART0  0x3FF4_0000
            │                                        │     GPIO   0x3FF4_4000
            │                                        │     RTC    0x3FF4_8000
            │                                        │     I2C0   0x3FF5_3000
            │ Reserved                               │
0x3FC0_0000 ├────────────────────────────────────────┤
0x3FBF_FFFF │ External SRAM via cache    4 MB        │◄── data bus
0x3F80_0000 ├────────────────────────────────────────┤
0x3F7F_FFFF │ External flash via cache   4 MB        │◄── data bus
0x3F40_0000 ├────────────────────────────────────────┤
            │ Reserved                               │
0x0000_0000 └────────────────────────────────────────┘
```

Do not copy S2 addresses (`0x3F40_xxxx`) into a QEMU `-machine esp32` build, and do not copy ESP32 addresses (`0x3FF4_xxxx`) onto the Feather.

---

## LSM6DSOX (STEMMA QT) — register map

This is not a CPU. There is no 32-bit address space. The “memory” is a **7-bit register index** `0x00`–`0x7F` on I2C address `0x6A` (or `0x6B` if the D0 jumper is closed). Each cell is 8 bits. The six IMU numbers are pairs of those cells, little-endian.

I2C write: `START, 0xD4, reg, [data…], STOP`.  
I2C read: write the register index, then `RESTART, 0xD5`, then data. With `CTRL3_C.IF_INC` set, the index advances after each byte.

A second bank (embedded functions / sensor hub) overlays the same `0x00`–`0x7F` when `FUNC_CFG_ACCESS` bit 7 or bit 6 is set. Leave that register at `0x00` for accel and gyro.

```
0x7F ┌──────────────────────────────────────────────┐
0x7E │ FIFO_DATA_OUT   tag + X/Y/Z L,H     7 bytes  │  0x78–0x7E
0x78 ├──────────────────────────────────────────────┤
     │ Reserved                                     │
0x76 ├──────────────────────────────────────────────┤
0x75 │ X/Y/Z_OFS_USR                       user off │
0x73 ├──────────────────────────────────────────────┤
0x72 │ UI_INT_OIS, UI_CTRL1–3_OIS          OIS cfg  │
0x6F ├──────────────────────────────────────────────┤
     │ Reserved                                     │
0x64 ├──────────────────────────────────────────────┤
0x63 │ INTERNAL_FREQ_FINE                           │
0x62 │ I3C_BUS_AVB                                  │
0x61 │ S4S_DT_REG                                   │
0x60 ├──────────────────────────────────────────────┤
0x5F │ MD2_CFG                                      │
0x5E │ MD1_CFG                                      │
0x5D │ tap / wake / free-fall thresholds            │  0x56–0x5D
0x56 ├──────────────────────────────────────────────┤
0x55 │ UI_OUT gyro + accel (OIS chain)     12 bytes │  0x4A–0x55
0x4A ├──────────────────────────────────────────────┤
0x49 │ UI_STATUS_REG_OIS                            │
0x49 ├──────────────────────────────────────────────┤
     │ Reserved                                     │
0x44 ├──────────────────────────────────────────────┤
0x43 │ TIMESTAMP0–3                        4 bytes  │
0x40 ├──────────────────────────────────────────────┤
     │ Reserved                                     │
0x3C ├──────────────────────────────────────────────┤
0x3B │ FIFO_STATUS2                                 │
0x3A │ FIFO_STATUS1                                 │
0x39 │ EMB / FSM / MLC / MASTER status              │
0x35 ├──────────────────────────────────────────────┤
     │ Reserved                                     │
0x2E ├──────────────────────────────────────────────┤
0x2D │ OUT accel   AX AY AZ   6 bytes      ← read   │  0x28–0x2D
0x28 ├──────────────────────────────────────────────┤
0x27 │ OUT gyro    GX GY GZ   6 bytes      ← read   │  0x22–0x27
0x22 ├──────────────────────────────────────────────┤
0x21 │ OUT_TEMP_H                                   │
0x20 │ OUT_TEMP_L                                   │
0x1F │ Reserved                                     │
0x1E │ STATUS_REG   bit0 XLDA, bit1 GDA, bit2 TDA   │
0x1D │ D6D_SRC                                      │
0x1C │ TAP_SRC                                      │
0x1B │ WAKE_UP_SRC                                  │
0x1A │ ALL_INT_SRC                                  │
0x19 │ CTRL1_XL … CTRL10_C                 config   │  0x10–0x19
0x10 ├──────────────────────────────────────────────┤
0x0F │ WHO_AM_I   reads 0x6C                        │
0x0E │ INT2_CTRL                                    │
0x0D │ INT1_CTRL                                    │
0x0C │ COUNTER_BDR_REG2                             │
0x0B │ COUNTER_BDR_REG1                             │
0x0A │ FIFO_CTRL4                                   │
0x07 │ FIFO_CTRL1                    (0x07–0x0A)    │
0x06 │ S4S_RR                                       │
0x04 │ S4S_TPH                                      │
0x03 │ Reserved                                     │
0x02 │ PIN_CTRL                                     │
0x01 │ FUNC_CFG_ACCESS                              │
0x00 │ Reserved                                     │
0x00 └──────────────────────────────────────────────┘
```

### The 12-byte sample, expanded

Each axis is two consecutive 8-bit registers. Low byte first.

```
        gyro burst from 0x22                 accel burst from 0x28
        ┌────┬────┬────┬────┬────┬────┐      ┌────┬────┬────┬────┬────┬────┐
        │ XL │ XH │ YL │ YH │ ZL │ ZH │      │ XL │ XH │ YL │ YH │ ZL │ ZH │
        └────┴────┴────┴────┴────┴────┘      └────┴────┴────┴────┴────┴────┘
reg:     22   23   24   25   26   27          28   29   2A   2B   2C   2D
axis:       GX         GY         GZ             AX         AY         AZ
             int16 LE               int16 LE          int16 LE
```

`value = (int16_t)((XH << 8) | XL)`.

With the init values in `hw/drivers/stemma-qt.S` (±2 g, ±250 dps):

- accel: `raw * 0.061 mg/LSB`
- gyro: `raw * 8.75 mdps/LSB`
- +1 g on an axis is about `0x4009` (16393)

Registers the firmware must hit first: `0x0F` (`WHO_AM_I` = `0x6C`), then `0x10` / `0x11` / `0x12` to turn the converters on and enable auto-increment.
