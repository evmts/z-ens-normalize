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

    /* Each rejection reaches C callers with its own code and message. The names
     * are ENSIP-15 fixtures. Out of memory cannot be provoked through this API. */
    const struct {
        const char *name;
        ZensErrorCode code;
        const char *message;
    } rejections[] = {
        {"a\xe2\x82", ZENS_ERROR_INVALID_UTF8, "Invalid UTF-8 encoding"},
        {"te--st", ZENS_ERROR_INVALID_LABEL_EXTENSION, "Invalid label extension (-- at positions 2-3)"},
        {"ad\xd1\x96" "das", ZENS_ERROR_ILLEGAL_MIXTURE, "Illegal script mixture"},
        {"\xce\xb1\xce\xb2\xce\xb1", ZENS_ERROR_WHOLE_CONFUSABLE, "Whole confusable"},
        {"a_b", ZENS_ERROR_LEADING_UNDERSCORE, "Leading underscore"},
        {"'a", ZENS_ERROR_FENCED_LEADING, "Fenced leading"},
        {"a'\xe2\x80\x99" "a", ZENS_ERROR_FENCED_ADJACENT, "Fenced adjacent"},
        {"gm\xe2\x80\x99", ZENS_ERROR_FENCED_TRAILING, "Fenced trailing"},
        {"te st", ZENS_ERROR_DISALLOWED_CHARACTER, "Disallowed character"},
        {".eth", ZENS_ERROR_EMPTY_LABEL, "Empty label"},
        {"\xcc\x83", ZENS_ERROR_CM_LEADING, "Combining mark leading"},
        {"\xf0\x9f\x92\xa9\xcc\x83", ZENS_ERROR_CM_AFTER_EMOJI, "Combining mark after emoji"},
        {"\xd8\xa2\xd9\x8d\xd9\x8d", ZENS_ERROR_NSM_DUPLICATE, "Non-spacing mark duplicate"},
        {"\xd8\xa5\xd8\x90\xd8\x91\xd8\x92\xd8\x93", ZENS_ERROR_NSM_EXCESSIVE, "Non-spacing mark excessive"}
    };
    for (size_t i = 0; i < sizeof(rejections) / sizeof(rejections[0]); i++) {
        const uint8_t *name = (const uint8_t *)rejections[i].name;
        const ZensResult results[] = {zens_normalize(name, 0), zens_beautify(name, 0)};
        for (size_t j = 0; j < 2; j++) {
            if (results[j].error_code != rejections[i].code) {
                fprintf(stderr, "rejection %zu: expected %d, got %d\n", i, (int)rejections[i].code,
                        (int)results[j].error_code);
            }
            CHECK(results[j].error_code == rejections[i].code);
            CHECK(results[j].data == NULL && results[j].len == 0);
            CHECK(strcmp(zens_error_message(results[j].error_code), rejections[i].message) == 0);
        }
    }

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
