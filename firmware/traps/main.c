// This file is the firmware for the Phase 8 demo: it times fib(24) with the mcycle counter, then runs an illegal instruction on purpose. The trap handler prints mcause / mepc / mtval and returns past the bad instruction, so the program carries on. Then it starts over.

// LED register at address 0x0200_0000, UART at 0x0200_0008 (bit 0 = busy)
#define LED (*(volatile unsigned int *)0x02000000)
#define UART (*(volatile unsigned int *)0x02000008)

// Wait length; set by the Makefile (DELAY=10 for simulation)
#ifndef DELAY
#define DELAY 300000
#endif

// Read a CSR by name: csrr is one instruction, so this is inline assembly
#define CSR_READ(name) ({ unsigned int v; asm volatile ("csrr %0, " #name : "=r"(v)); v; })
#define CSR_WRITE(name, v) asm volatile ("csrw " #name ", %0" : : "r"(v))

void delay(int n) {
    for (volatile int i = 0; i < n; i++);
}

void uart_putc(char c) {
    while (UART & 1) {
    }
    UART = c;
}

void uart_puts(const char *s) {
    while (*s != 0) {
        uart_putc(*s);
        s++;
    }
}

// 8 hex digits: RV32I has no divide instruction, so no decimal printing
void uart_puthex(unsigned int v) {
    for (int shift = 28; shift >= 0; shift -= 4) {
        uart_putc("0123456789abcdef"[(v >> shift) & 0xf]);
    }
}

unsigned int fib(int n) {
    unsigned int a = 0, b = 1;
    for (int i = 0; i < n; i++) {
        unsigned int next = a + b;
        a = b;
        b = next;
    }
    return a;
}

// Trap handler: interrupt("machine") makes GCC save every register it uses and end with mret
// aligned(4): mtvec ignores the low 2 bits, so the handler must start at a multiple of 4
__attribute__((interrupt("machine"), aligned(4)))
void trap_handler(void) {
    unsigned int cause = CSR_READ(mcause);
    unsigned int epc = CSR_READ(mepc);
    unsigned int tval = CSR_READ(mtval);
    uart_puts("trap: mcause=");
    uart_puthex(cause);
    uart_puts(" mepc=");
    uart_puthex(epc);
    uart_puts(" mtval=");
    uart_puthex(tval);
    uart_puts("\r\n");
    CSR_WRITE(mepc, epc + 4); // return to the instruction after the bad one
}

int main(void) {
    unsigned int led = 0;
    CSR_WRITE(mtvec, trap_handler);
    while (1) {
        unsigned int start = CSR_READ(mcycle);
        unsigned int result = fib(24);
        unsigned int cycles = CSR_READ(mcycle) - start;
        uart_puts("fib(24) = ");
        uart_puthex(result);
        uart_puts(" in ");
        uart_puthex(cycles);
        uart_puts(" cycles\r\n");

        asm volatile (".word 0xffffffff"); // illegal instruction: traps with mcause 2, mtval = ffffffff
        uart_puts("back from trap\r\n");

        led ^= 1;
        LED = led;
        delay(DELAY);
    }
}