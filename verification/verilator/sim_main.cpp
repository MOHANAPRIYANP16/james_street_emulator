// ============================================================================
// sim_main.cpp - Local WSL Verilator smoke test for ProtocolForge RTL
// Verifies reset, ena gating, register RW, load/run/HALT, idle abort,
// malformed frame HOST_ERR, unsafe SET_OD, and PC63 overflow.
// ============================================================================
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include "Vtt_um_mohanapriyan_protocolforge.h"
#include "verilated.h"

static Vtt_um_mohanapriyan_protocolforge* dut = nullptr;
static uint64_t g_cycles = 0;

static void check(bool cond, const char* msg) {
    if (!cond) {
        std::fprintf(stderr, "FAIL [cycle %llu]: %s\n",
                     (unsigned long long)g_cycles, msg);
        std::exit(1);
    }
}

static void tick() {
    dut->clk = 0;
    dut->eval();
    dut->clk = 1;
    dut->eval();
    g_cycles++;
}

static void do_reset(int n = 5, bool use_ena = false) {
    dut->ui_in = 0x04; // CS_N=1, SCK=0, MOSI=0
    dut->uio_in = 0xFF;
    if (use_ena) {
        dut->rst_n = 1;
        dut->ena = 0;
    } else {
        dut->rst_n = 0;
        dut->ena = 1;
    }
    dut->eval();
    check(dut->uio_oe == 0x00, "reset/ena=0 must mask uio_oe immediately");
    for (int i = 0; i < n; i++) tick();
    dut->rst_n = 1;
    dut->ena = 1;
    for (int i = 0; i < 4; i++) tick();
}

static uint64_t spi_frame(int bit_len, uint64_t tx_bits) {
    uint64_t rx = 0;
    dut->ui_in = 0x00; // CS_N=0, SCK=0
    for (int i = 0; i < 4; i++) tick();

    for (int b = bit_len - 1; b >= 0; b--) {
        uint8_t mosi = (tx_bits >> b) & 1u;
        dut->ui_in = (mosi << 1); // SCK=0
        for (int i = 0; i < 10; i++) tick();
        dut->ui_in = (mosi << 1) | 0x01; // SCK=1
        tick();
        rx = (rx << 1) | (dut->uo_out & 1u);
        for (int i = 0; i < 9; i++) tick();
        dut->ui_in = (mosi << 1); // SCK=0
    }
    for (int i = 0; i < 4; i++) tick();
    dut->ui_in = 0x04; // CS_N=1
    for (int i = 0; i < 4; i++) tick();
    check((dut->uo_out & 1u) == 0, "MISO must be 0 when CS_N=1");
    check((dut->uo_out & 0xC0u) == 0, "uo_out[7:6] must be 0");
    return rx;
}

static void write_ins(uint8_t addr, uint32_t word) {
    uint64_t f = ((uint64_t)0x10 << 40) | ((uint64_t)addr << 32) | word;
    spi_frame(48, f);
}

static void write_reg(uint8_t idx, uint8_t val) {
    uint64_t f = ((uint64_t)0x11 << 16) | ((uint64_t)idx << 8) | val;
    spi_frame(24, f);
}

static uint8_t read_reg(uint8_t idx) {
    uint64_t f = ((uint64_t)0x12 << 16) | ((uint64_t)idx << 8);
    return (uint8_t)(spi_frame(24, f) & 0xFFu);
}

static void expect_status(uint8_t exp_flags, uint8_t exp_code, uint8_t* out_pc = nullptr, const char* tag = "") {
    uint64_t rx = spi_frame(32, 0x13000000ULL);
    uint8_t flags = (rx >> 16) & 0xFFu;
    uint8_t code  = (rx >> 8) & 0xFFu;
    uint8_t pc    = rx & 0x3Fu;
    if (out_pc) *out_pc = pc;
    if (flags != exp_flags || code != exp_code) {
        std::fprintf(stderr, "FAIL [%s]: flags=0x%02x(exp 0x%02x) code=0x%02x(exp 0x%02x) pc=%u\n",
                     tag, flags, exp_flags, code, exp_code, pc);
        std::exit(1);
    }
}

static void wait_idle(int max_clks = 10000) {
    for (int i = 0; i < max_clks; i++) {
        if ((dut->uo_out & 0x04u) == 0) return;
        tick();
    }
    check(false, "wait_idle timeout");
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    dut = new Vtt_um_mohanapriyan_protocolforge;

    // 1. Reset status = 0x10
    do_reset(5, false);
    expect_status(0x10, 0x00, nullptr, "init_reset");

    // 2. Register RW across all 8 registers
    for (int r = 0; r < 8; r++) {
        uint8_t v = (uint8_t)(0xA0 + r);
        write_reg(r, v);
        check(read_reg(r) == v, "register readback mismatch");
    }

    // 3. Load & execute MOVI R1, 0x5A; HALT
    write_ins(0, 0x5200005Au); // MOVI R1, 0x5A
    write_ins(1, 0xE0000000u); // HALT
    spi_frame(16, 0x2000u);    // START @0
    wait_idle();
    expect_status(0x12, 0x00, nullptr, "movi_halt");
    check(read_reg(1) == 0x5A, "R1 should be 0x5A after execution");

    // 4. Malformed frame (47-bit write) sets HOST_ERR (0x1A because DONE still set)
    spi_frame(47, 0x100000000000ULL >> 1);
    expect_status(0x1A, 0x00, nullptr, "malformed_47b");
    spi_frame(8, 0x22u); // CLEAR
    expect_status(0x10, 0x00, nullptr, "after_clear");

    // 5. Idle abort sets fault 0x04
    spi_frame(8, 0x21u);
    expect_status(0x14, 0x04, nullptr, "idle_abort");
    spi_frame(8, 0x22u);

    // 6. Unsafe SET_OD sets fault 0x02 and releases OE
    write_ins(0, 0x20000101u); // SET_OE 0x01, 0x01
    write_ins(1, 0x30000101u); // SET_OD 0x01, 0x01 (unsafe!)
    spi_frame(16, 0x2000u);
    wait_idle();
    expect_status(0x14, 0x02, nullptr, "unsafe_od");
    check(dut->uio_oe == 0x00, "OE must be 0 after fault 0x02");
    spi_frame(8, 0x22u);

    // 7. PC63 fall-through overflow sets fault 0x05, PC stays 63, side effect commits
    write_ins(63, 0x58000077u); // MOVI R4, 0x77
    spi_frame(16, 0x203Fu);     // START @63
    wait_idle();
    uint8_t pc = 0;
    expect_status(0x14, 0x05, &pc, "pc63_overflow");
    check(pc == 63, "PC must remain 63 on overflow");
    check(read_reg(4) == 0x77, "R4 side effect must commit on overflow");

    // 8. ena=0 synchronous reset
    do_reset(5, true);
    expect_status(0x10, 0x00, nullptr, "ena_reset");
    check(read_reg(4) == 0x00, "R4 must be cleared by ena=0");

    // 9. Single-host idle_frame check: busy read_reg rejected cleanly
    write_ins(0, 0x4000C350u); // WAIT 50000
    write_ins(1, 0xE0000000u); // HALT
    spi_frame(16, 0x2000u);
    uint64_t r = spi_frame(24, 0x120100ULL);
    check((r & 0xFFu) == 0x00, "busy read_reg must return 0");
    expect_status(0x09, 0x00, nullptr, "busy_read_err");
    spi_frame(8, 0x21u); // ABORT
    expect_status(0x1C, 0x04, nullptr, "abort_busy");

    std::printf("PASS Verilator smoke (%llu cycles)\n", (unsigned long long)g_cycles);
    delete dut;
    return 0;
}
