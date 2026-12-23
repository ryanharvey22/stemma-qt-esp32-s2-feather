.section .text
.global main
.type   main, @function
.align 4

main:
    ret 0

.Lmain_loop:
    j .Lmain_loop
    .size main, . - main