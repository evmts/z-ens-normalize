#include "z_ens_normalize.h"
#include <stdio.h>
#include <string.h>

#define CHECK(condition) do { \
    if (!(condition)) { \
        fprintf(stderr, "C API check failed at line %d: %s\n", __LINE__, #condition); \
        return 1; \
    } \
} while (0)

int main(void) {
    CHECK(zens_init() == ZENS_SUCCESS);

    const uint8_t explicit_input[] = {'N', 'i', 'c', 'k', '.', 'E', 'T', 'H'};
    ZensResult result = zens_normalize(explicit_input, sizeof explicit_input);
    CHECK(result.error_code == ZENS_SUCCESS);
    CHECK(result.len == 8 && memcmp(result.data, "nick.eth", result.len) == 0);
    zens_free(result);

    /* NULL inputs must fail safely with ZENS_ERROR_INVALID_UTF8 */
    result = zens_normalize(NULL, 0);
    CHECK(result.error_code == ZENS_ERROR_INVALID_UTF8);
    CHECK(result.data == NULL && result.len == 0);
    zens_free(result);

    result = zens_beautify(NULL, 0);
    CHECK(result.error_code == ZENS_ERROR_INVALID_UTF8);
    CHECK(result.data == NULL && result.len == 0);
    zens_free(result);

    /* Embedded NUL byte with explicit length must be rejected */
    const uint8_t embedded_nul[] = {'a', '\0', 'b'};
    result = zens_normalize(embedded_nul, sizeof embedded_nul);
    CHECK(result.error_code == ZENS_ERROR_DISALLOWED_CHARACTER);
    CHECK(result.data == NULL && result.len == 0);
    zens_free(result);

    const uint8_t malformed[] = {'a', 0xe2, 0x82};
    result = zens_normalize(malformed, sizeof malformed);
    CHECK(result.error_code == ZENS_ERROR_INVALID_UTF8);
    CHECK(result.data == NULL && result.len == 0);
    zens_free(result);

    zens_normalize_into(&result, (const uint8_t *)"a..eth", 0);
    CHECK(result.error_code == ZENS_ERROR_EMPTY_LABEL);
    CHECK(result.data == NULL && result.len == 0);
    zens_free_result(&result);
    CHECK(strcmp(zens_error_message(result.error_code), "Empty label") == 0);
    CHECK(strcmp(zens_error_message(12345), "Unknown error") == 0);

    /* Every documented error code maps to a specific non-unknown message */
    const ZensErrorCode known_codes[] = {
        ZENS_SUCCESS,
        ZENS_ERROR_OUT_OF_MEMORY,
        ZENS_ERROR_INVALID_UTF8,
        ZENS_ERROR_INVALID_LABEL_EXTENSION,
        ZENS_ERROR_ILLEGAL_MIXTURE,
        ZENS_ERROR_WHOLE_CONFUSABLE,
        ZENS_ERROR_LEADING_UNDERSCORE,
        ZENS_ERROR_FENCED_LEADING,
        ZENS_ERROR_FENCED_ADJACENT,
        ZENS_ERROR_FENCED_TRAILING,
        ZENS_ERROR_DISALLOWED_CHARACTER,
        ZENS_ERROR_EMPTY_LABEL,
        ZENS_ERROR_CM_LEADING,
        ZENS_ERROR_CM_AFTER_EMOJI,
        ZENS_ERROR_NSM_DUPLICATE,
        ZENS_ERROR_NSM_EXCESSIVE
    };
    for (size_t i = 0; i < sizeof(known_codes) / sizeof(known_codes[0]); i++) {
        const char *msg = zens_error_message(known_codes[i]);
        CHECK(msg != NULL && msg[0] != '\0');
        CHECK(strcmp(msg, "Unknown error") != 0);
    }
    CHECK(strcmp(zens_error_message(ZENS_ERROR_UNKNOWN), "Unknown error") == 0);

    /* Greek xi beautification: non-Greek label becomes uppercase Xi; Greek label stays lowercase */
    const char xi_only[] = "\xce\xbe.eth";
    const char xi_upper[] = "\xce\x9e.eth";
    result = zens_beautify((const uint8_t *)xi_only, 0);
    CHECK(result.error_code == ZENS_SUCCESS);
    CHECK(result.len == sizeof xi_upper - 1 && memcmp(result.data, xi_upper, result.len) == 0);
    zens_free(result);

    const char emoji[] = "🏴‍☠.eth";
    const char beautiful[] = "🏴‍☠️.eth";
    uint8_t *buffer = zens_alloc(sizeof emoji);
    CHECK(buffer != NULL);
    memcpy(buffer, emoji, sizeof emoji);
    zens_beautify_into(&result, buffer, 0);
    CHECK(result.error_code == ZENS_SUCCESS);
    CHECK(result.len == sizeof beautiful - 1);
    CHECK(memcmp(result.data, beautiful, result.len) == 0);
    zens_free_result(&result);
    zens_dealloc(buffer, sizeof emoji);
    zens_dealloc(NULL, 0);
    buffer = zens_alloc(0);
    CHECK(buffer != NULL);
    zens_dealloc(buffer, 0);
    zens_deinit();

    CHECK(zens_init() == ZENS_SUCCESS);
    result = zens_normalize((const uint8_t *)"", 0);
    CHECK(result.error_code == ZENS_SUCCESS && result.len == 0 && result.data == NULL);
    zens_free(result);
    zens_deinit();
    return 0;
}
