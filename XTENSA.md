# Xtensa instruction set on the ESP32-S2

The Feather CPU is a single **Xtensa LX7**. Instructions are 24-bit, plus 16-bit forms from the Code Density option. The assembler accepts names in either case: `s32i` and `S32I` are the same instruction.

This page covers the instructions and registers this S2 core actually has. It is a working reference for `hw/xtensa/`, not the full Cadence ISA manual.

Sources: Cadence *Xtensa Instruction Set Architecture Summary*; ESP32-S2 TRM v1.3 chapters 3 and 8; `xtensa-esp32s2-elf-gcc` core configuration.

---

## What this core has

| Feature | On this ESP32-S2 |
| --- | --- |
| Byte order | Little-endian |
| Address registers | 64 physical, 16 visible as `a0`–`a15` |
| Windowed registers | Yes |
| 16-bit density instructions | Yes |
| `L32R` literal loads | Yes |
| 16-bit and 32-bit multiply | Yes |
| 32-bit divide | Yes |
| Zero-overhead loops (`LOOP`) | No |
| Floating point | No |
| Boolean registers | No |
| MAC16 | No |
| `S32C1I` atomic compare-and-swap | No |

Operand order is **destination first** for arithmetic and loads, and **value, base, offset** for stores:

```asm
addi    a2, a2, 4        /* a2 = a2 + 4 */
l32i    a3, a2, 0        /* a3 = memory[a2] */
s32i    a4, a2, 0        /* memory[a2] = a4 */
```

There is no form such as `addi 1 a2 a2 4`.

---

## Registers

### Address registers

Each instruction names up to three of the 16 visible registers `a0`–`a15`. With windowing enabled, those 16 names slide over the 64 physical registers.

| Register | Name | Usual role |
| --- | --- | --- |
| `a0` | return address | Set by `call0` / `call4` / … |
| `a1` | `sp` | Stack pointer |
| `a2`–`a7` | arguments | First six argument words; return value starts in `a2` |
| `a8`–`a11` | scratch | Caller-saved in the `call0` ABI |
| `a12`–`a15` | saved | Callee-saved in the `call0` ABI; `a15` can be a frame pointer |

The stack grows downward. The stack pointer stays 16-byte aligned.

Two calling conventions exist:

- **`call0` ABI.** `call0` writes the return address into `a0` and does not rotate the register window. Return with `ret`. The Makefile builds with `-mabi=call0`.
- **Windowed ABI.** `call4` / `call8` / `call12` rotate the window. The callee starts with `entry`, and returns with `retw`. `a0` and `a1` must keep the return address and stack pointer.

`call0` and windowed calls can both exist on this core. A function entered with `call0` returns with `ret`. A function entered with `call4` returns with `retw`. Mixing them without matching the return instruction is undefined.

### Other CPU state

| State | Access | Role |
| --- | --- | --- |
| `PC` | branches, calls, jumps | Byte address of the current instruction |
| `SAR` | `ssr`, `ssl`, `ssai`, `wsr.sar` | Shift amount, 0–32 |
| Special registers | `rsr`, `wsr`, `xsr` | `PS`, `WINDOWBASE`, interrupt state, and so on |
| `THREADPTR` | `rur`, `wur` | Thread pointer. This is a user register, so `rsr THREADPTR` is rejected |

A write to most special registers needs a following sync before the next instruction depends on it. `rsync` waits until earlier `wsr` / `xsr` writes are visible to later register fields. `isync` also refetches instructions. `esync` waits before a later instruction uses a register value. `dsync` waits before a later load or store uses an address.

---

## Memory rules on this chip

Addresses below `0x40000000` use the data bus. Addresses `0x40000000`–`0x4FFFFFFF` use the instruction bus. From `0x50000000` both buses share the address.

- Data-bus loads and stores may be byte, halfword, or word, and must be aligned to that size.
- Instruction-bus data access must be a 32-bit aligned word. Only `l32i`, `l32i.n`, `l32r`, `s32i`, and `s32i.n` can do that.
- The same SRAM appears twice: instruction window `0x40020000` and data window `0x3FFB0000`. Code is fetched from the instruction window. Byte loads of a string need the data window.

Load and store offsets are **bytes**, and the assembler encodes them. The address is `base + offset`.

| Instruction | Offset | Alignment |
| --- | --- | --- |
| `l8ui`, `s8i` | 0–255 | any byte |
| `l16ui`, `l16si`, `s16i` | 0–510, multiple of 2 | 2 bytes |
| `l32i`, `s32i` | 0–1020, multiple of 4 | 4 bytes |
| `l32i.n`, `s32i.n` | 0–60, multiple of 4 | 4 bytes |

`l16si` sign-extends the halfword. `l8ui` and `l16ui` zero-extend.

Without the unaligned-exception option, a misaligned word access uses the aligned word that contains that address. Firmware should still keep word accesses aligned.

`memw` orders memory accesses before it against memory accesses after it. Use it between accesses to a peripheral register when order matters. `extw` orders all external effects, including memory.

---

## Loads and stores

```asm
l8ui    a3, a2, 0        /* a3 = zero-extended byte at a2 */
l16ui   a3, a2, 0        /* a3 = zero-extended halfword at a2 */
l16si   a3, a2, 0        /* a3 = sign-extended halfword at a2 */
l32i    a3, a2, 0        /* a3 = word at a2 */
s8i     a3, a2, 0        /* store low byte of a3 */
s16i    a3, a2, 0        /* store low halfword of a3 */
s32i    a3, a2, 0        /* store all 32 bits of a3 */
```

`l32r a2, literal` loads a 32-bit constant from a literal pool. The literal must sit at a lower address than the `l32r`, within 256 KiB. The assembler writes the pool when a constant does not fit in the instruction, which is why `movi a2, 0x60000000` becomes an `l32r`. Put `.literal` in the same IRAM window as the code that loads it. This project’s linker script already collects `*(.literal .literal.*)` into `.text`.

---

## Moves and constants

```asm
movi    a2, -2048        /* signed 12-bit constant, -2048..2047 */
movi    a2, 2047
movi.n  a2, 16           /* narrow form, -32..95 */
mov     a2, a3           /* a2 = a3; assembler spelling of a register copy */
mov.n   a2, a3
```

A `movi` outside `-2048..2047` is accepted by this assembler and turned into an `l32r` from a literal.

Conditional moves, used to avoid a branch:

| Instruction | Effect |
| --- | --- |
| `moveqz a2, a3, a4` | if `a4 == 0`, `a2 = a3` |
| `movnez a2, a3, a4` | if `a4 != 0`, `a2 = a3` |
| `movltz a2, a3, a4` | if `a4 < 0`, `a2 = a3` |
| `movgez a2, a3, a4` | if `a4 >= 0`, `a2 = a3` |

---

## Arithmetic

```asm
add     a2, a3, a4       /* a2 = a3 + a4 */
sub     a2, a3, a4       /* a2 = a3 - a4 */
addi    a2, a3, -128     /* immediate -128..127 */
addmi   a2, a3, 256      /* immediate is a multiple of 256, -32768..32512 */
neg     a2, a3           /* a2 = -a3 */
abs     a2, a3
```

`addx2`, `addx4`, and `addx8` add a register shifted left by 1, 2, or 3 bits. `subx2`, `subx4`, and `subx8` do the same for subtract. These are the usual way to scale an index by 2, 4, or 8.

```asm
addx4   a2, a3, a4       /* a2 = a4 + (a3 << 2) */
```

Comparisons that produce 0 or 1:

```asm
salt    a2, a3, a4       /* a2 = 1 if a3 < a4, signed */
saltu   a2, a3, a4       /* a2 = 1 if a3 < a4, unsigned */
```

Overflow is not trapped. Results wrap at 32 bits.

### Multiply, divide, and other integer options

| Instruction | Effect |
| --- | --- |
| `mull a2, a3, a4` | low 32 bits of `a3 * a4` |
| `muluh a2, a3, a4` | high 32 bits of unsigned `a3 * a4` |
| `mulsh a2, a3, a4` | high 32 bits of signed `a3 * a4` |
| `mul16u a2, a3, a4` | unsigned 16×16 → 32 |
| `mul16s a2, a3, a4` | signed 16×16 → 32 |
| `quou a2, a3, a4` | unsigned `a3 / a4` |
| `quos a2, a3, a4` | signed `a3 / a4` |
| `remu a2, a3, a4` | unsigned remainder |
| `rems a2, a3, a4` | signed remainder |
| `min`, `max` | signed minimum or maximum |
| `minu`, `maxu` | unsigned minimum or maximum |
| `sext a2, a3, 7` | sign-extend from bit 7 |
| `clamps a2, a3, 7` | signed clamp |
| `nsa a2, a3` | shift needed to normalize a signed value |
| `nsau a2, a3` | count leading zeros |

Division by zero raises an exception.

---

## Bitwise logic

```asm
and     a2, a3, a4
or      a2, a3, a4
xor     a2, a3, a4
```

There is no immediate form. Build the mask in a register first, often with `movi`.

---

## Shifts

Immediate shifts:

```asm
slli    a2, a3, 1        /* left logical, 1..31 */
srli    a2, a3, 4        /* right logical, 0..15 */
srai    a2, a3, 4        /* right arithmetic, 0..31 */
extui   a2, a3, 4, 8     /* shift right 4, keep 8 bits */
```

`srli` stops at 15. A larger logical right shift uses `extui`.

Variable shifts use `SAR`:

```asm
ssr     a4               /* SAR = a4, for a right shift */
ssl     a4               /* SAR prepared for a left shift */
ssai    4                /* SAR = 4 */
srl     a2, a3           /* a2 = a3 >> SAR, logical */
sra     a2, a3           /* arithmetic right shift by SAR */
sll     a2, a3           /* left shift by SAR */
src     a2, a3, a4       /* funnel shift of a3:a4 by SAR */
```

`ssa8l a3` sets `SAR` from the low bits of an address so `src` can assemble an unaligned word from two aligned loads.

---

## Branches, jumps, calls

Conditional branches compare and jump in one instruction. They are PC-relative. A branch that is too far away has to be rewritten as a skip over a `j`.

```asm
beqz    a2, .Ldone       /* branch if a2 == 0 */
bnez    a2, .Lloop
bltz    a2, .Lneg
bgez    a2, .Lnonneg

beq     a2, a3, .Lequal
bne     a2, a3, .Ldiff
blt     a2, a3, .Lless       /* signed */
bge     a2, a3, .Lge
bltu    a2, a3, .Lbelow      /* unsigned */
bgeu    a2, a3, .Lae

beqi    a2, 4, .Lfour
bnei    a2, 0, .Lnonzero
blti    a2, 8, .Lsmall
bgei    a2, 8, .Lbig
bltui   a2, 8, .Lsmall_u
bgeui   a2, 8, .Lbig_u
```

`beqi`, `bnei`, `blti`, and `bgei` accept only these signed immediates: `-1, 1, 2, 3, 4, 5, 6, 7, 8, 10, 12, 16, 32, 64, 128, 256`.

`bltui` and `bgeui` accept: `32768, 65536, 2, 3, 4, 5, 6, 7, 8, 10, 12, 16, 32, 64, 128, 256`.

Bit tests:

```asm
bbci    a2, 3, .Lclear   /* branch if bit 3 of a2 is clear */
bbsi    a2, 3, .Lset
bbc     a2, a3, .Lclear  /* bit number comes from a3 */
bbs     a2, a3, .Lset
bany    a2, a3, .Lhit    /* branch if any masked bit is set */
bnone   a2, a3, .Lmiss
ball    a2, a3, .Lall
bnall   a2, a3, .Lnotall
```

Unconditional control flow:

```asm
j       .Lhalt           /* PC-relative jump */
jx      a2               /* jump to address in a2 */
call0   main             /* a0 = return address; jump to main */
callx0  a2               /* same, target address in a2 */
ret                      /* jump to address in a0 */
ret.n
```

`call0` requires a 4-byte-aligned target. The stored return address is the address of the `call0` plus 3. `ret` uses that value.

Density branches `beqz.n` and `bnez.n` only jump forward, and only a short distance.

Windowed calls, when that ABI is in use:

```asm
call4   func
call8   func
call12  func
callx4  a8
entry   a1, 32           /* rotate window, allocate 32 bytes of stack */
retw
retw.n
```

Window overflow and underflow handlers use `l32e`, `s32e`, `rfwo`, `rfwu`, `rotw`, and `movsp`.

---

## Special registers

```asm
rsr     a2, PS           /* a2 = PS */
wsr     a2, PS           /* PS = a2 */
xsr     a2, PS           /* swap a2 and PS */
rsr.ps  a2               /* same instructions, dotted spelling */
wsr.ps  a2
```

After `wsr` of a control register, emit the matching sync before relying on the new value. `start.S` uses `rsync` after each of those writes.

Registers this assembler accepts for the S2, among others:

| Register | Role |
| --- | --- |
| `SAR` | Shift amount |
| `WINDOWBASE` | Which physical register is the current `a0` |
| `WINDOWSTART` | Which windows are live; bit *n* set means window *n* is live |
| `PS` | Processor status |
| `EPC1`, `EXCCAUSE`, `EXCVADDR`, `EXCSAVE1`, `DEPC` | Level-1 exception state |
| `EPC2`–`EPC7`, `EPS2`–`EPS7`, `EXCSAVE2`–`EXCSAVE7` | Higher-level interrupt state |
| `INTERRUPT` | Pending interrupt bits, read |
| `INTSET`, `INTCLEAR` | Set or clear software interrupt bits |
| `INTENABLE` | Interrupt enable bits |
| `CCOUNT` | Cycle counter |
| `CCOMPARE0`–`CCOMPARE2` | Timer compare values |
| `VECBASE` | Base address of the relocatable vector table |
| `MISC0`–`MISC3` | Scratch registers for exception code |
| `ICOUNT`, `ICOUNTLEVEL`, `IBREAKENABLE`, `IBREAKA0`, `DBREAKA0`, `DBREAKC0`, `DEBUGCAUSE`, `DDR` | Debug |

The vector-base register is spelled `VECBASE`. `VECTBASE` is rejected.

`THREADPTR` uses the user-register instructions:

```asm
rur     a2, THREADPTR
wur     a2, THREADPTR
```

---

## Processor status (`PS`)

`PS` is special register 230.

| Bits | Field | Meaning |
| --- | --- | --- |
| 0–3 | `INTLEVEL` | Mask interrupts at this level and below |
| 4 | `EXCM` | Exception mode. Level-1 interrupts stay masked while this is 1 |
| 5 | `UM` | User vector mode. Selects the user exception vector |
| 8–11 | `OWB` | Window base saved by an overflow or underflow |
| 16–17 | `CALLINC` | Window increment requested by the last windowed call |
| 18 | `WOE` | Window overflow detection enable |

After reset, `INTLEVEL` is 15 and `EXCM` is 1, so interrupts are masked until startup code changes `PS`.

`INTLEVEL = 0` means interrupts above level 0 can be taken, if `EXCM` is clear and the matching `INTENABLE` bit is set. `INTLEVEL = 15` masks the ordinary interrupt levels.

On this chip, CPU interrupts 0–31 sit at priority levels 1–5, plus an NMI. A higher level wins. Level-1 handling uses `EPC1` and returns with `rfe`. Higher levels save `PS` in `EPSn` and return with `rfi`.

Useful values:

```text
0x00040020    WOE=1, UM=1, INTLEVEL=0
0x0000001F    reset-like: INTLEVEL=15, EXCM=1, windowing off
```

`0x00040020` turns window overflow checks on. That matches the windowed ABI. The `call0` ABI leaves `WOE` clear, because `call0` does not rotate the window.

---

## Exception and interrupt instructions

```asm
rsil    a2, 1            /* a2 = old PS; set INTLEVEL to 1 */
waiti   0                /* set INTLEVEL to 0 and wait for an interrupt */
rfe                      /* return from a level-1 exception */
rfi     2                /* return from a level-2 interrupt */
rfde                     /* return from a double exception */
syscall
ill                      /* raise an illegal-instruction exception */
break   1, 1
nop
```

`waiti 0` is the usual idle instruction after startup has nothing else to run.

---

## 16-bit density forms

When the operands fit, the assembler may shorten an instruction. The `.n` spelling requests the short form explicitly.

| Short form | Same operation as | Limit |
| --- | --- | --- |
| `add.n` | `add` | |
| `addi.n` | `addi` | immediate `-1` or `1..15` |
| `mov.n` | register copy | |
| `movi.n` | `movi` | immediate `-32..95` |
| `l32i.n`, `s32i.n` | word load or store | offset `0..60` |
| `beqz.n`, `bnez.n` | branch on zero | short forward offset |
| `ret.n` | `ret` | |
| `retw.n` | `retw` | |
| `nop.n` | `nop` | |

Prefixing the wide mnemonic with an underscore, as in `_l32i`, keeps the 24-bit encoding.

---

## ESP32-S2 additions

The S2 assembler also accepts `rer` and `wer`. These are Espressif instructions for the CPU’s external register interface:

```asm
rer     a3, a2           /* read external register addressed by a2 into a3 */
wer     a3, a2           /* write a3 to the external register addressed by a2 */
```

Ordinary peripherals, including UART0, are memory-mapped and use `l32i` / `s32i`.

---

## Instructions this core does not have

These names belong to other Xtensa configurations. The S2 assembler rejects them:

- `loop`, `loopnez`, `loopgtz`
- floating-point instructions
- `s32c1i`
- `const16`
- Boolean-register branches

A counted loop is written with an ordinary compare and branch, as in the `.bss` clear in `start.S`.

---

## Reading a small sequence

The `.bss` clear uses four instructions:

```asm
.Lbss_loop:
    s32i    a4, a2, 0        /* memory[a2] = a4, and a4 is 0 */
    addi    a2, a2, 4        /* point at the next word */
    bltu    a2, a3, .Lbss_loop
```

`a2` walks from `_bss_start` toward `_bss_end`. Each `s32i` writes one zero word. `addi` advances by 4 because a word is 4 bytes. `bltu` repeats while the unsigned address in `a2` is still below `_bss_end`.

A UART transmit is the same store, aimed at a peripheral address:

```asm
movi    a2, 0x60000000   /* UART0 FIFO; assembler emits l32r */
movi    a3, 'H'
s32i    a3, a2, 0
```

`0x60000000` does not fit in `movi`, so the constant lives in a literal and `l32r` brings it into `a2`. The `s32i` then writes the character to the FIFO.
