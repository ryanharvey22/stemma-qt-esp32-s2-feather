.section .text
.global uart_init
.global uart_putc
.global uart_puts
.align 4

uart_init:
    ret
    .size   uart_init, . - uart_init

    .align 4
uart_putc:
    movi    a3, 0x60000000  /* we re putting the base address of UART0 into a3 */
.Ltx_wait:
    l32i    a4, a3, 0x1C
    extui   a4, a4, 16, 8
    bgeui   a4, 128, .Ltx_wait
    s32i    a2, a3, 0
    ret
    .size   uart_putc, . - uart_putc

    .align 4
uart_puts:
    addi    sp, sp, -16     /* sp is another name for a1 which is the stack pointer
                               we are moving the pointer down by 16 bytes. We are
                               freeing up memory to use for this function  */

    s32i    a0, sp, 0       /* save the memory address of that new memory block */
    s32i    a12, sp, 4      /* save a12 just above that new memory block */
    mov     a12, a2         /* now we move the value of a2 into a12 */

.Lputs_loop:
    l8ui    a2, a12, 0
    beqz    a2, .Lputs_done
    call0   uart_putc
    addi    a12, a12, 1
    j       .Lputs_loop


.Lputs_done:
    l32i    a12, sp, 4
    l32i    a0, sp, 0
    addi    sp, sp, 16
    ret
    .size   uart_puts, . - uart_puts