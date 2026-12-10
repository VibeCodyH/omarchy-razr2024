.section .text
.global _start

_start:
    b       stub_entry          /* 0x00: code0 */
    .word   0                   /* 0x04: code1 */
    .quad   0x0                 /* 0x08: text_offset (patched) */
    .quad   0x0                 /* 0x10: image_size  (patched) */
    .quad   0x000000000000000a  /* 0x18: flags (patched from real Image) */
    .quad   0                   /* 0x20: res2 */
    .quad   0                   /* 0x28: res3 */
    .quad   0                   /* 0x30: res4 */
    .ascii  "ARM\x64"           /* 0x38: magic */
    .word   0                   /* 0x3c: res5 */

stub_entry:
    /* Safely copy incoming LK FDT into our own prefix at _start + 0x100000 (never touch arbitrary phys addrs!) */
    cbz     x0, load_dtb
    ldr     w9, [x0]
    ldr     w10, =0xedfe0dd0
    cmp     w9, w10
    b.ne    load_dtb

    ldr     w11, [x0, #4]
    rev     w11, w11
    ldr     w12, =0x0f0000
    cmp     w11, w12
    csel    w11, w12, w11, hi
    add     w11, w11, #7
    and     w11, w11, #~7

    adr     x13, _start
    add     x13, x13, #0x100000
    mov     x14, #0
copy_loop:
    cmp     x14, x11
    b.hs    copy_done
    ldr     x15, [x0, x14]
    str     x15, [x13, x14]
    add     x14, x14, #8
    b       copy_loop
copy_done:
    dsb     sy

load_dtb:
    /* Point x0 at our embedded mt6878-motorola-aito.dtb at _start + 0x1000 */
    adr     x0, _start
    add     x0, x0, #0x1000
    mov     x1, xzr
    mov     x2, xzr
    mov     x3, xzr
    /* Jump to real Linux 7.2 Image at _start + 0x200000 (2 MiB aligned) */
    adr     x16, _start
    add     x16, x16, #0x200000
    br      x16
