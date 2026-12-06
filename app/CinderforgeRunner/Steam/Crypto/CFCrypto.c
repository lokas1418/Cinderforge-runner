#include "CFCrypto.h"

#include <CommonCrypto/CommonCryptor.h>
#include <string.h>

int cf_aes256_ecb_decrypt(const uint8_t key[32],
                          const uint8_t *input,
                          size_t len,
                          uint8_t *output) {
    if (key == NULL || input == NULL || output == NULL || (len % 16) != 0) {
        return -1;
    }
    size_t written = 0;
    CCCryptorStatus status = CCCrypt(
        kCCDecrypt,
        kCCAlgorithmAES,
        kCCOptionECBMode,
        key,
        32,
        NULL,
        input,
        len,
        output,
        len,
        &written
    );
    return status == kCCSuccess ? 0 : (int)status;
}

int cf_aes256_cbc_decrypt_pkcs7(const uint8_t key[32],
                                const uint8_t iv[16],
                                const uint8_t *input,
                                size_t len,
                                uint8_t *output,
                                size_t *out_len) {
    if (key == NULL || iv == NULL || input == NULL || output == NULL || out_len == NULL) {
        return -1;
    }
    size_t written = 0;
    CCCryptorStatus status = CCCrypt(
        kCCDecrypt,
        kCCAlgorithmAES,
        kCCOptionPKCS7Padding,
        key,
        32,
        iv,
        input,
        len,
        output,
        len,
        &written
    );
    if (status != kCCSuccess) {
        return (int)status;
    }
    *out_len = written;
    return 0;
}

uint32_t cf_adler32(const uint8_t *data, size_t len) {
    uint32_t a = 1;
    uint32_t b = 0;
    const uint32_t mod = 65521;
    for (size_t i = 0; i < len; i++) {
        a = (a + data[i]) % mod;
        b = (b + a) % mod;
    }
    return (b << 16) | a;
}

uint32_t cf_crc32(const uint8_t *data, size_t len) {
    uint32_t crc = 0xFFFFFFFFu;
    for (size_t i = 0; i < len; i++) {
        crc ^= data[i];
        for (int bit = 0; bit < 8; bit++) {
            uint32_t mask = -(crc & 1u);
            crc = (crc >> 1) ^ (0xEDB88320u & mask);
        }
    }
    return ~crc;
}
