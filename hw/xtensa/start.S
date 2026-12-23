.section .text.start, "ax"
.global _start
.type _start, @function
.align 4

_start:
    /* Initialize the stack pointer to the top of the DRAM. 
     * This is defined in the linker script. */
     movi   sp, _stack_top

    /* This configures the processor status (PS) register.
     *   WOE: Enable Windowed Register Overflow/Underflow (bit 18) = 1 
     *   UM:  User Vector Mode (allows windowed exceptions) (bit 5) = 1
     *   INTELEVEL: Enable interrupts (or 0xF to mask all) (bit 0..3) = 0 (or 0xF to mask all) 
     * Value: (1 << 18) | (1 << 5) = 0x00040020 */
    movi   a2, 0x00040020
    wsr    a2, PS
    rsync

    /* Now reset WindowBase and WindowStart for clean windowed ABI calls. */
    movi   a2, 0
    wsr    a2, WINDOWBASE
    rsync
    movi   a2, 1
    wsr    a2, WINDOWSTART
    rsync

    /* Set vector base address (if using custom interrupt/exception vectors). */
    movi    a2, _vecbase
    wsr     a2, VECTBASE
    rsync

    /* Zero initialize the .bss section. */
    movi    a2, _bss_start
    movi    a3, _bss_end
    movi    a4, 0
    bgeu    a2, a3, .Lbss_done

.Lbss_loop:
    s32i    a4, a2, 0          /* write a4 at address a2 */
    addi    a2, a2, 4          /* a2 now points at the next 32-bit word */
    bltu    a2, a3, .Lbss_loop /* if a2 < a3, loop again */
.Lbss_done:
    call0   main

.Lhalt:
    waiti   0
    j       .Lhalt

    .size   _start, . - _start

# the uart console UART0 starts at 0x60000000