#include "JITModule.h"

#include <errno.h>
#include <libkern/OSCacheControl.h>
#include <mach/mach.h>
#include <signal.h>
#include <string.h>
#include <sys/sysctl.h>
#include <sys/types.h>
#include <unistd.h>

#ifndef CS_DEBUGGED
#define CS_DEBUGGED 0x10000000
#endif
#ifndef CS_OPS_STATUS
#define CS_OPS_STATUS 0
#endif
#ifndef P_TRACED
#define P_TRACED 0x00000800
#endif

extern int csops(pid_t pid, unsigned int ops, void *useraddr, size_t usersize);

static size_t cf_align_page(size_t size) {
    return (size + (CF_JIT_PAGE_SIZE - 1u)) & ~(size_t)(CF_JIT_PAGE_SIZE - 1u);
}

bool cf_jit_cs_debugged(void) {
    uint32_t flags = 0;
    if (csops(getpid(), CS_OPS_STATUS, &flags, sizeof(flags)) != 0) {
        return false;
    }
    return (flags & CS_DEBUGGED) != 0;
}

bool cf_jit_debugger_attached(void) {
    int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
    struct kinfo_proc info;
    memset(&info, 0, sizeof(info));
    size_t size = sizeof(info);
    if (sysctl(mib, 4, &info, &size, NULL, 0) != 0) {
        return false;
    }
    return (info.kp_proc.p_flag & P_TRACED) != 0;
}

static void cf_sigtrap_handler(int sig, siginfo_t *info, void *context) {
    (void)info;
    ucontext_t *uc = (ucontext_t *)context;
    uint64_t pc = uc->uc_mcontext->__ss.__pc;
    /* brk #0xf00d encoding */
    if ((pc & 3u) != 0 || *(const uint32_t *)(uintptr_t)pc != 0xd43e01a0u) {
        struct sigaction dfl;
        memset(&dfl, 0, sizeof(dfl));
        dfl.sa_handler = SIG_DFL;
        sigaction(sig, &dfl, NULL);
        return;
    }
    uc->uc_mcontext->__ss.__pc += 4;
    uc->uc_mcontext->__ss.__x[0] = 0;
}

void cf_jit_install_trap_fallback(void) {
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_flags = SA_SIGINFO;
    sa.sa_sigaction = cf_sigtrap_handler;
    sigaction(SIGTRAP, &sa, NULL);
}

__attribute__((noinline, optnone))
void *cf_jit26_prepare_region(void *addr, size_t len) {
    register void *x0 __asm__("x0") = addr;
    register size_t x1 __asm__("x1") = len;
    __asm__ volatile(
        "mov x16, #1\n"
        "brk #0xf00d\n"
        : "+r"(x0)
        : "r"(x1)
        : "x16", "memory"
    );
    return x0;
}

__attribute__((noinline, optnone))
void cf_jit26_detach(void) {
    __asm__ volatile(
        "mov x16, #0\n"
        "brk #0xf00d\n"
        ::: "x16", "memory"
    );
}

int64_t cf_jit_execute_return_42(void) {
    if (!cf_jit_cs_debugged()) {
        return -2;
    }

    /* Calling brk with CS_DEBUGGED set but no live debugger crashes.
     * Install a fallback; a real StikDebug script still wins the exception. */
    cf_jit_install_trap_fallback();

    const size_t size = cf_align_page(CF_JIT_PAGE_SIZE);
    mach_port_t task = mach_task_self();

    /* TXM path (M5 iPad Pro / iPadOS 27): debugger allocates RX. */
    void *rx_ptr = cf_jit26_prepare_region(NULL, size);
    if (rx_ptr == NULL) {
        return -1;
    }

    vm_address_t rw_addr = 0;
    vm_prot_t cur_prot = 0;
    vm_prot_t max_prot = 0;
    kern_return_t kr = vm_remap(
        task,
        &rw_addr,
        size,
        0,
        VM_FLAGS_ANYWHERE,
        task,
        (vm_address_t)rx_ptr,
        FALSE,
        &cur_prot,
        &max_prot,
        VM_INHERIT_NONE
    );
    if (kr != KERN_SUCCESS) {
        return -1;
    }

    kr = vm_protect(task, rw_addr, size, FALSE, VM_PROT_READ | VM_PROT_WRITE);
    if (kr != KERN_SUCCESS) {
        vm_deallocate(task, rw_addr, size);
        return -1;
    }

    /* mov x0, #42; ret */
    const uint32_t code[2] = {
        0xD2800540u,
        0xD65F03C0u,
    };
    memcpy((void *)rw_addr, code, sizeof(code));
    sys_icache_invalidate(rx_ptr, sizeof(code));

    typedef int64_t (*cf_jit_fn)(void);
    int64_t result = ((cf_jit_fn)rx_ptr)();

    vm_deallocate(task, rw_addr, size);
    return result;
}

CFJITStatus cf_jit_probe_status(int64_t *out_result) {
    if (out_result) {
        *out_result = 0;
    }
    if (!cf_jit_cs_debugged()) {
        return CFJITStatusNoJIT;
    }
    if (!cf_jit_debugger_attached()) {
        /* Sticky CS_DEBUGGED after a tool attached and left. Still try. */
    }
    int64_t result = cf_jit_execute_return_42();
    if (out_result) {
        *out_result = result;
    }
    if (result == 42) {
        return CFJITStatusExecutedOK;
    }
    if (result == -2) {
        return CFJITStatusNoDebugger;
    }
    if (cf_jit_debugger_attached() || cf_jit_cs_debugged()) {
        return CFJITStatusAttached;
    }
    return CFJITStatusFailed;
}
