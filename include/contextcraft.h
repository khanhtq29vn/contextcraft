#ifndef CONTEXTCRAFT_H
#define CONTEXTCRAFT_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ABI v1. UTF-8 strings use explicit byte lengths and may contain embedded NULs
   except for paths. Handles and returned buffers are released by this library.
   Callers must serialize access and destruction of each handle.
   Every non-NULL input pointer must cover its declared length or array count.
   Inputs are borrowed for the call. NULL is valid only with zero length/count,
   except optional error pointers and free(NULL). Freed handles must not be reused.
   Owned native source/output payloads are wiped before release or scratch reuse.
   This does not erase caller memory or opaque third-party allocations. */
typedef struct cc_engine cc_engine;
typedef struct cc_analysis cc_analysis;
typedef struct cc_artifact cc_artifact;
typedef struct cc_tokenizer cc_tokenizer;

typedef struct { const uint8_t *data; size_t len; } cc_bytes;
typedef struct {
    cc_bytes path;
    cc_bytes source;
    cc_bytes language;
    uint32_t has_source;
} cc_input;

enum cc_status {
    CC_OK = 0,
    CC_INVALID_ARGUMENT = 1,
    CC_OUT_OF_MEMORY = 2,
    CC_IO = 3,
    CC_SECRETS_DETECTED = 4,
    CC_RUNTIME = 5
};

/* Error strings are static. SIZE_MAX means no file diagnostic.
   Line and column are one-based, or zero when unavailable. */
typedef struct {
    int code;
    const char *name;
    size_t file;
    const char *stage;
    size_t line;
    size_t column;
} cc_error;

uint32_t cc_abi_version(void);
int cc_engine_new(cc_engine **out, cc_error *error);
void cc_engine_free(cc_engine *engine);
int cc_engine_analyze_path(cc_engine *, cc_bytes root, cc_bytes config_json, cc_analysis **out, cc_error *);
/* Read explicit repository-relative paths without discovery exclusions. */
int cc_engine_analyze_files(cc_engine *, cc_bytes root, const cc_bytes *paths, size_t count, cc_bytes config_json, cc_analysis **out, cc_error *);
int cc_engine_analyze_inputs(cc_engine *, const cc_input *, size_t count, cc_bytes root, cc_bytes config_json, cc_analysis **out, cc_error *);
void cc_analysis_free(cc_analysis *);
int cc_analysis_metadata(const cc_analysis *, cc_bytes *out, cc_error *);
int cc_engine_generate(cc_engine *, const cc_analysis *, cc_bytes config_json, cc_artifact **out, cc_error *);
void cc_artifact_free(cc_artifact *);
/* Content is borrowed until cc_artifact_free and must not be buffer-freed. */
int cc_artifact_content(const cc_artifact *, cc_bytes *out, cc_error *);
int cc_artifact_metadata(const cc_artifact *, cc_bytes *out, cc_error *);
/* Only free owned buffers from the metadata functions. Clears the buffer. */
void cc_buffer_free(cc_bytes *);
int cc_tokenizer_new(cc_bytes encoding, cc_tokenizer **out, cc_error *);
void cc_tokenizer_free(cc_tokenizer *);
int cc_tokenizer_count_batch(const cc_tokenizer *, const cc_bytes *, size_t count, size_t *out, cc_error *);

#ifdef __cplusplus
}
#endif
#endif
