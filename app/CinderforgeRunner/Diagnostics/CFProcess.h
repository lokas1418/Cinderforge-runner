#pragma once

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// `os_proc_available_memory()` — bytes the process may still allocate.
uint64_t cf_available_memory(void);

#ifdef __cplusplus
}
#endif
