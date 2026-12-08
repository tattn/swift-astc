#ifndef CASTC_H
#define CASTC_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define CASTC_API __attribute__((visibility("default")))

typedef struct castc_encoder castc_encoder;

/// Creates an encoder for 8-bit RGBA images. Returns 0 and sets `encoder`, or returns an astcenc error code.
CASTC_API int castc_encoder_create(uint32_t block_x, uint32_t block_y, int is_srgb, float quality,
                                   uint32_t thread_count, castc_encoder **encoder);
CASTC_API void castc_encoder_destroy(castc_encoder *encoder);

/// Encodes top-to-bottom rows of 8-bit RGBA pixels into `output`, spreading the work over the encoder's threads.
/// Returns 0, or an astcenc error code.
CASTC_API int castc_encoder_compress(castc_encoder *encoder, const uint8_t *pixels, uint32_t width, uint32_t height,
                                     uint8_t *output, size_t output_size);

CASTC_API const char *castc_error_string(int error);

/// Halves an 8-bit RGBA image (to no less than one pixel) by averaging 2×2 pixels. With `is_srgb`, the color
/// channels are averaged in linear light, as a GPU filters an sRGB texture.
CASTC_API void castc_downsample(const uint8_t *pixels, uint32_t width, uint32_t height, int is_srgb, uint8_t *output);

#ifdef __cplusplus
}
#endif

#endif
