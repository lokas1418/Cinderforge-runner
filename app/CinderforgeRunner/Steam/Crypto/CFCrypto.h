#pragma once

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// AES-256-ECB, no padding. `len` must be a multiple of 16.
/// Returns 0 on success.
int cf_aes256_ecb_decrypt(const uint8_t key[32],
                          const uint8_t *input,
                          size_t len,
                          uint8_t *output);

/// AES-256-CBC with PKCS7. Writes plaintext length to `out_len`.
/// `output` must be at least `len` bytes.
int cf_aes256_cbc_decrypt_pkcs7(const uint8_t key[32],
                                const uint8_t iv[16],
                                const uint8_t *input,
                                size_t len,
                                uint8_t *output,
                                size_t *out_len);

uint32_t cf_adler32(const uint8_t *data, size_t len);
uint32_t cf_crc32(const uint8_t *data, size_t len);

#ifdef __cplusplus
}
#endif
