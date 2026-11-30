#ifndef QUICKTOK_MEMORY_H
#define QUICKTOK_MEMORY_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Loads build-generated embedded counting tables. No runtime files or external
 * serialized buffers are accepted. o200k must be 0 or 1. NULL means failure. */
typedef struct qt_tokenizer qt_tokenizer;
qt_tokenizer* qt_load_embedded(int o200k);
/* NULL is accepted. A non-NULL handle must be freed exactly once, with no counts in flight. */
void qt_tokenizer_free(qt_tokenizer* tokenizer);
/* Handle must be live; text must be readable for length bytes. NULL text is allowed
 * only for zero length. Returns SIZE_MAX on failure, including inputs > UINT32_MAX.
 * Special-token markers are counted as plain text. Concurrent counts are supported. */
size_t qt_count(const qt_tokenizer* tokenizer, const char* text, size_t length);

#ifdef __cplusplus
}
#endif

#endif
