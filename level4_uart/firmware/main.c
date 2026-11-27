// This file is the firmware: it prints 'Hello from RISC-V!' over the UART 
// and blinks the red LED, forever.

// LED register at address 0x0200_0000 (bits 0-2 = red, green, blue)
#define LED (*(volatile unsigned int *)0x02000000)

// UART (write = send the low byte, read bit 0 = busy)
#define UART (*(volatile unsigned int *)0x02000008)

// Wait length; set by the Makefile (DELAY=10 for simulation)
#ifndef DELAY
#define DELAY 300000
#endif

// Busy-wait for n loop turns
void delay(int n) {
    for (volatile int i = 0; i < n; i++);
}

// Send one character: wait until the UART is free, then write it
void uart_putc(char c) {
    while (UART & 1) {
        // wait
    }
    UART = c;
}

// Send a string, one character at a time, up to the 0 at its end
void uart_puts(const char *s) {
    while (*s != 0) {
        uart_putc(*s);
        s++;
    }
}

int main(void) {
    unsigned int led = 0;
    while (1) {
       uart_puts("Hello from RISC-V!\r\n");
       led ^= 1;
       LED = led;
       delay(DELAY);
    }
}
