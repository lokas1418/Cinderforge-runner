#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// iPadOS uses 16 KiB pages. Round JIT sizes to this.
#define CF_JIT_PAGE_SIZE 0x4000u

/// Result of the overnight PoC: write `mov x0, #42; ret` and execute it.
typedef enum {
    CFJITStatusNoJIT = 0,
    CFJITStatusAttached = 1,
    CFJITStatusExecutedOK = 2,
    CFJITStatusFailed = 3,
    CFJITStatusNoDebugger = 4,
} CFJITStatus;

/// CS_DEBUGGED via csops. Sticky after a debugger detaches.
bool cf_jit_cs_debugged(void);

/// True while a debugger currently holds the process (P_TRACED).
bool cf_jit_debugger_attached(void);

/// Install a SIGTRAP fallback so an unanswered `brk #0xf00d` returns NULL
/// instead of crashing. A live debugger still sees the BRK first.
void cf_jit_install_trap_fallback(void);

/// Universal iOS 26/27 protocol: x16 = 1, brk #0xf00d.
/// Pass NULL to ask the script to allocate RX (`_M`).
void *cf_jit26_prepare_region(void *addr, size_t len);

/// Universal protocol: x16 = 0, brk #0xf00d. Detach after every initial RX
/// region has been prepared. Later regions cannot be prepared.
void cf_jit26_detach(void);

/// Dual-map helper: debugger-allocated RX plus a writable alias via vm_remap.
/// Returns 42 on success, -2 if CS_DEBUGGED is clear, -1 on mapping failure.
int64_t cf_jit_execute_return_42(void);

/// Combined status for the SwiftUI badge.
CFJITStatus cf_jit_probe_status(int64_t *out_result);

#ifdef __cplusplus
}
#endif
