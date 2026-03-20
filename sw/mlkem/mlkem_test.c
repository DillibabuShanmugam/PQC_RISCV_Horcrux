// ============================================================================
// ML-KEM ISE Test Suite for H_v1 HORCRUX Coprocessor
// Runs on CVE2 RISC-V core, exercises all ISE operation groups
// ============================================================================

#include "mlkem_ise.h"
#include <stdint.h>

#define MLKEM_Q 3329
#define MLKEM_N 256

// Minimal UART output for status
volatile uint32_t *UART_TX = (volatile uint32_t *)0x20000000;
volatile uint32_t *GPIO    = (volatile uint32_t *)0x20001000;
volatile uint32_t *TRIGGER = (volatile uint32_t *)0x20001004;

void uart_putc(char c) { *UART_TX = c; }
void uart_puts(const char *s) { while(*s) uart_putc(*s++); }
void trigger_high() { *TRIGGER = 1; }
void trigger_low()  { *TRIGGER = 0; }

// Test 1: Barrett reduction (ML-KEM NTT core operation)
int test_barrett() {
    int32_t a = 5000, result;
    ISE_BARRETT_K(result, a);
    return (result == 1671) ? 1 : 0;
}

// Test 2: Montgomery multiplication (ML-KEM NTT butterfly)
int test_montgomery() {
    int32_t a = 65536, result;
    ISE_MONT_K(result, a, 0);
    return (result == 1) ? 1 : 0;
}

// Test 3: CADDQ (ML-KEM post-NTT normalization)
int test_caddq() {
    int32_t a = -100, result;
    ISE_CADDQ(result, a);
    return (result == 3229) ? 1 : 0;
}

// Test 4: CBD2 noise sampling (ML-KEM keygen)
int test_cbd2() {
    uint32_t sample = 0x00000003;
    int32_t result;
    ISE_CBD2_1(result, sample);
    return (result == 2) ? 1 : 0;
}

// Test 5: Keccak chi (shared hash operation)
int test_keccak_chi() {
    uint32_t c = 0xDEADBEEF;
    uint32_t a = 0x12345678, b = 0xAAAAAAAA;
    uint32_t result;
    ISE_SET_C(c);  // acc_c = c
    ISE_BCOP32_AB(result, a, b);  // result = a ^ (~b & c)
    return (result == 0x4631423D) ? 1 : 0;
}

// Test 6: Compress d=4 (ML-KEM ciphertext encoding)
int test_compress() {
    int32_t coeff = 1000, result;
    ISE_COMPRESS_1(result, coeff);
    return (result == 5) ? 1 : 0;
}

// Test 7: Karatsuba GF(2) multiply (HQC polynomial arithmetic)
int test_karatsuba() {
    uint32_t a = 3, b = 5, result;
    ISE_KARATS_1(result, a, b);
    return (result == 0xF) ? 1 : 0;
}

// Test 8: Rejection sampling (ML-DSA/SLH-DSA)
int test_rej_uniform() {
    uint32_t sample = 0x00100000, result;
    ISE_REJ_UNIFORM(result, sample);
    return (result == 0x80100000) ? 1 : 0;
}

// Test 9: Simplified NTT butterfly using Barrett + Montgomery
// Demonstrates the core ML-KEM polynomial multiplication flow
int test_ntt_butterfly() {
    // Butterfly: a' = a + t*w, b' = a - t*w (mod Q)
    // Using Barrett for reduction
    int32_t a = 1000, t = 2000, w = 17;  // twiddle factor
    int32_t tw, a_prime, b_prime, temp;

    // t * w (would use Montgomery in real NTT)
    tw = (t * w) % MLKEM_Q;  // Software multiply for now

    // Barrett reduce the product
    int32_t product = t * w;  // = 34000
    ISE_BARRETT_K(tw, product);  // 34000 mod 3329

    // a' = (a + tw) mod Q
    temp = a + tw;
    if (temp >= MLKEM_Q) temp -= MLKEM_Q;
    a_prime = temp;

    // b' = (a - tw) mod Q
    temp = a - tw;
    if (temp < 0) temp += MLKEM_Q;
    b_prime = temp;

    // Verify: 34000 mod 3329 = 34000 - 10*3329 = 34000 - 33290 = 710
    // a' = 1000 + 710 = 1710
    // b' = 1000 - 710 = 290
    return (a_prime == 1710 && b_prime == 290) ? 1 : 0;
}

// Test 10: XOR3 (Keccak theta step)
int test_xor3() {
    uint32_t a = 0x11111111, b = 0x22222222, result;
    // acc_c still = 0xDEADBEEF from test 5
    ISE_XOR3(result, a, b);
    return (result == 0xED9E8DDC) ? 1 : 0;
}

// Main: Run all tests, report via GPIO/UART
int main() {
    int pass = 0, total = 10;

    uart_puts("ML-KEM ISE Test Suite\r\n");

    trigger_high();  // Start trigger for FI window

    pass += test_barrett();
    pass += test_montgomery();
    pass += test_caddq();
    pass += test_cbd2();
    pass += test_keccak_chi();
    pass += test_compress();
    pass += test_karatsuba();
    pass += test_rej_uniform();
    pass += test_ntt_butterfly();
    pass += test_xor3();

    trigger_low();  // End trigger

    // Report via GPIO: all-pass = GPIO[0]=1
    *GPIO = (pass == total) ? 0x1 : 0x0;

    // Report via UART
    if (pass == total)
        uart_puts("ALL 10 TESTS PASSED\r\n");
    else {
        uart_puts("FAILED: ");
        uart_putc('0' + pass);
        uart_puts("/10\r\n");
    }

    // Signal end-of-computation via core status
    // Write pass count to a known memory location for USB readback
    volatile uint32_t *STATUS = (volatile uint32_t *)0x10000FF0;
    *STATUS = (pass << 1) | 0x1;  // {pass_count, eoc_flag}

    while(1);  // Halt
    return 0;
}
