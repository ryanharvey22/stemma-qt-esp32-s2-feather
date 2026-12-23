.section .text
.global uart_init
.global uart_putc
.global uart_puts
.align 4

uart_init:
    ret
    .size uart_init, . - uart_init

/* the character to transmit is in a2 */
    .align 4
uart_putc:
    movi a3, 0x60000000     /* we are base addres of UART0 in a3 */
.Ltx_wait:
    l32i a4, a3, 0x1C       /* load UART_STATUS */
    extui a4, a4, 16, 8     /* tx FIFO byte count */

    .align 4
uart_puts:

.Lputs_loop:
    l8ui a2, a12, 0         /* next byte. string must be in DRAM */

.Lputs_done: