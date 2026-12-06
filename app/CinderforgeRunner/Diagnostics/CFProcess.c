#include "CFProcess.h"

#include <os/proc.h>

uint64_t cf_available_memory(void) {
    return (uint64_t)os_proc_available_memory();
}
