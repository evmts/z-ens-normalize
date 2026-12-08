#include <stdio.h>
#include "z_ens_normalize.h"

static void show(const char *label, ZensResult result) {
    if (result.error_code == ZENS_SUCCESS) {
        printf("%s: %.*s\n", label, (int)result.len, (const char *)result.data);
        zens_free(result);
    } else {
        printf("%s: %d %s\n", label, (int)result.error_code,
               zens_error_message(result.error_code));
    }
}

int main(void) {
    show("normalize", zens_normalize((const uint8_t *)"Nick.ETH", 0));
    show("beautify", zens_beautify((const uint8_t *)"ξ.eth", 0));
    show("invalid", zens_normalize((const uint8_t *)"a..eth", 0));
    return 0;
}
