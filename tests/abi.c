/* Exercise the public header against the shared library, including malformed
   inputs backed by real allocations. Forged or dangling pointers are outside
   the ABI contract and deliberately excluded. */
#include "contextcraft.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define CHECK(condition) do { if (!(condition)) { fprintf(stderr, "ABI check failed at line %d: %s\n", __LINE__, #condition); abort(); } } while (0)
#define TEXT(value) ((cc_bytes){(const uint8_t *)(value), sizeof(value) - 1})

static uint32_t next(uint32_t *state) {
    *state = *state * UINT32_C(1664525) + UINT32_C(1013904223);
    return *state;
}

static void boundaries(cc_engine *engine) {
    cc_error error = {0};
    cc_analysis *analysis = NULL;
    cc_artifact *artifact = NULL;
    cc_bytes bytes = {NULL, 17};
    const cc_bytes empty = {NULL, 0};
    const cc_bytes invalid = {NULL, SIZE_MAX};
    CHECK(cc_abi_version() == 1);
    CHECK(cc_engine_new(NULL, &error) == CC_INVALID_ARGUMENT);
    CHECK(error.code == CC_INVALID_ARGUMENT && error.stage == NULL);
    CHECK(cc_engine_analyze_inputs(NULL, NULL, 0, empty, empty, &analysis, &error) == CC_INVALID_ARGUMENT);
    CHECK(analysis == NULL);
    CHECK(cc_engine_analyze_inputs(engine, NULL, 1, empty, empty, &analysis, &error) == CC_INVALID_ARGUMENT);
    CHECK(cc_engine_analyze_inputs(engine, NULL, 0, empty, invalid, &analysis, &error) == CC_INVALID_ARGUMENT);
    CHECK(cc_engine_analyze_files(engine, TEXT("."), NULL, 1, empty, &analysis, &error) == CC_INVALID_ARGUMENT);
    CHECK(cc_analysis_metadata(NULL, &bytes, &error) == CC_INVALID_ARGUMENT);
    CHECK(bytes.data == NULL && bytes.len == 0);
    CHECK(cc_artifact_content(NULL, &bytes, &error) == CC_INVALID_ARGUMENT);
    CHECK(bytes.data == NULL && bytes.len == 0);
    CHECK(cc_engine_generate(engine, NULL, empty, &artifact, &error) == CC_INVALID_ARGUMENT);
    CHECK(artifact == NULL);
    CHECK(cc_engine_analyze_inputs(engine, NULL, 0, empty, empty, &analysis, &error) == CC_OK);
    CHECK(error.code == 0 && error.name == NULL && error.stage == NULL && error.file == SIZE_MAX);
    CHECK(cc_engine_generate(engine, analysis, TEXT("{\"budget_tokens\":0}"), &artifact, &error) == CC_INVALID_ARGUMENT);
    CHECK(artifact == NULL);
    CHECK(cc_analysis_metadata(analysis, &bytes, &error) == CC_OK);
    CHECK(bytes.data != NULL && bytes.len > 0);
    cc_buffer_free(&bytes);
    CHECK(bytes.data == NULL && bytes.len == 0);
    cc_buffer_free(&bytes);
    cc_analysis_free(analysis);
    cc_analysis_free(NULL);
    cc_artifact_free(NULL);
    cc_tokenizer_free(NULL);
    cc_engine_free(NULL);
    cc_buffer_free(NULL);

    cc_tokenizer *tokenizer = NULL;
    CHECK(cc_tokenizer_new(invalid, &tokenizer, &error) == CC_INVALID_ARGUMENT);
    CHECK(tokenizer == NULL);
    CHECK(cc_tokenizer_new(TEXT("cl100k_base"), &tokenizer, &error) == CC_OK);
    CHECK(cc_tokenizer_count_batch(tokenizer, NULL, 0, NULL, &error) == CC_OK);
    CHECK(cc_tokenizer_count_batch(tokenizer, NULL, 1, NULL, &error) == CC_INVALID_ARGUMENT);
    size_t tokens = 0;
    CHECK(cc_tokenizer_count_batch(tokenizer, &invalid, 1, &tokens, &error) == CC_INVALID_ARGUMENT);
    const uint8_t malformed[] = {0xff, 0xfe};
    const cc_bytes bad_utf8 = {malformed, sizeof(malformed)};
    CHECK(cc_tokenizer_count_batch(tokenizer, &bad_utf8, 1, &tokens, &error) == CC_INVALID_ARGUMENT);
    cc_tokenizer_free(tokenizer);
}

static void mutate(cc_engine *engine, uint32_t seed) {
    uint8_t payload[128];
    for (size_t iteration = 0; iteration < 512; ++iteration) {
        const size_t len = next(&seed) % sizeof(payload);
        for (size_t i = 0; i < len; ++i) payload[i] = (uint8_t)(next(&seed) >> 24);
        cc_input input = {TEXT("fixture.txt"), TEXT("synthetic source\n"), {NULL, 0}, 1};
        cc_bytes config = {NULL, 0};
        switch (next(&seed) % 6) {
            case 0: input.path = (cc_bytes){payload, len}; break;
            case 1: input.source = (cc_bytes){payload, len}; break;
            case 2: input.language = (cc_bytes){payload, len}; break;
            case 3: config = (cc_bytes){payload, len}; break;
            case 4: input.has_source = next(&seed) % 4; break;
            default: input.source = (cc_bytes){NULL, len}; break;
        }
        cc_analysis *analysis = NULL;
        cc_error error = {0};
        const int status = cc_engine_analyze_inputs(engine, &input, 1, (cc_bytes){NULL, 0}, config, &analysis, &error);
        CHECK(status >= CC_OK && status <= CC_RUNTIME);
        CHECK(status == error.code);
        if (status != CC_OK) { CHECK(analysis == NULL); continue; }
        CHECK(analysis != NULL);
        cc_bytes metadata = {NULL, 0};
        CHECK(cc_analysis_metadata(analysis, &metadata, &error) == CC_OK);
        cc_buffer_free(&metadata);
        cc_artifact *artifact = NULL;
        const int generated = cc_engine_generate(engine, analysis, TEXT("{\"budget_tokens\":400}"), &artifact, &error);
        if (generated != CC_OK) {
            CHECK(generated == CC_INVALID_ARGUMENT && error.code == generated);
            CHECK(artifact == NULL);
            cc_analysis_free(analysis);
            continue;
        }
        cc_bytes content = {NULL, 0};
        CHECK(cc_artifact_content(artifact, &content, &error) == CC_OK);
        CHECK(content.data != NULL && content.len > 0);
        cc_artifact_free(artifact);
        cc_analysis_free(analysis);
    }
}

int main(void) {
    cc_engine *engine = NULL;
    cc_error error = {0};
    CHECK(cc_engine_new(&engine, &error) == CC_OK);
    boundaries(engine);
    mutate(engine, UINT32_C(1));
    mutate(engine, UINT32_C(0xdeadbeef));
    mutate(engine, UINT32_C(0x12345678));
    cc_engine_free(engine);
    puts("C ABI boundaries and 1536 seeded mutations passed");
    return 0;
}
