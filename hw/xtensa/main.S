.section .text
.global main
.type   main, @function
.align 4

main:
    call0   uart_init
    
    ret 0

.Lmain_loop:
    j .Lmain_loop
    .size main, . - main