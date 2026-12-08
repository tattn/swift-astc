#include "castc.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <thread>
#include <vector>

#include "astcenc/astcenc.h"

struct castc_encoder {
    astcenc_context *context;
    uint32_t thread_count;
};

int castc_encoder_create(uint32_t block_x, uint32_t block_y, int is_srgb, float quality, uint32_t thread_count,
                         castc_encoder **encoder)
{
    astcenc_config config;
    const astcenc_profile profile = is_srgb ? ASTCENC_PRF_LDR_SRGB : ASTCENC_PRF_LDR;
    astcenc_error error =
        astcenc_config_init(profile, block_x, block_y, 1, quality, ASTCENC_FLG_SELF_DECOMPRESS_ONLY, &config);
    if (error != ASTCENC_SUCCESS) {
        return error;
    }
    thread_count = std::max(thread_count, 1u);
    astcenc_context *context = nullptr;
    error = astcenc_context_alloc(&config, thread_count, &context, nullptr);
    if (error != ASTCENC_SUCCESS) {
        return error;
    }
    *encoder = new castc_encoder { context, thread_count };
    return ASTCENC_SUCCESS;
}

void castc_encoder_destroy(castc_encoder *encoder)
{
    if (!encoder) {
        return;
    }
    astcenc_context_free(encoder->context);
    delete encoder;
}

int castc_encoder_compress(castc_encoder *encoder, const uint8_t *pixels, uint32_t width, uint32_t height,
                           uint8_t *output, size_t output_size)
{
    void *slices[] = { const_cast<uint8_t *>(pixels) };
    astcenc_image image { width, height, 1, ASTCENC_TYPE_U8, slices };
    const astcenc_swizzle swizzle { ASTCENC_SWZ_R, ASTCENC_SWZ_G, ASTCENC_SWZ_B, ASTCENC_SWZ_A };
    // astcenc splits one image between the threads that call it with the same context.
    std::vector<astcenc_error> results(encoder->thread_count, ASTCENC_SUCCESS);
    std::vector<std::thread> threads;
    for (uint32_t index = 1; index < encoder->thread_count; index++) {
        threads.emplace_back([&, index] {
            results[index] = astcenc_compress_image(encoder->context, &image, &swizzle, output, output_size, index);
        });
    }
    results[0] = astcenc_compress_image(encoder->context, &image, &swizzle, output, output_size, 0);
    for (auto &thread : threads) {
        thread.join();
    }
    astcenc_compress_reset(encoder->context);
    const auto failure = std::find_if(results.begin(), results.end(), [](astcenc_error result) {
        return result != ASTCENC_SUCCESS;
    });
    return failure == results.end() ? ASTCENC_SUCCESS : *failure;
}

const char *castc_error_string(int error)
{
    return astcenc_get_error_string(astcenc_error(error));
}

namespace {

const std::array<float, 256> &srgb_to_linear()
{
    static const std::array<float, 256> table = [] {
        std::array<float, 256> table {};
        for (int value = 0; value < 256; value++) {
            const float srgb = float(value) / 255.0f;
            table[value] = srgb <= 0.04045f ? srgb / 12.92f : std::pow((srgb + 0.055f) / 1.055f, 2.4f);
        }
        return table;
    }();
    return table;
}

/// Indexed by linear light in 4096 steps, which round-trips every 8-bit sRGB value.
const std::array<uint8_t, 4096> &linear_to_srgb()
{
    static const std::array<uint8_t, 4096> table = [] {
        std::array<uint8_t, 4096> table {};
        for (int value = 0; value < 4096; value++) {
            const float linear = float(value) / 4095.0f;
            const float srgb = linear <= 0.0031308f ? linear * 12.92f : 1.055f * std::pow(linear, 1.0f / 2.4f) - 0.055f;
            table[value] = uint8_t(std::lround(std::clamp(srgb, 0.0f, 1.0f) * 255.0f));
        }
        return table;
    }();
    return table;
}

}

void castc_downsample(const uint8_t *pixels, uint32_t width, uint32_t height, int is_srgb, uint8_t *output)
{
    const uint32_t next_width = std::max(width / 2, 1u);
    const uint32_t next_height = std::max(height / 2, 1u);
    const auto &to_linear = srgb_to_linear();
    const auto &to_srgb = linear_to_srgb();
    for (uint32_t y = 0; y < next_height; y++) {
        const uint32_t y0 = std::min(y * 2, height - 1);
        const uint32_t y1 = std::min(y * 2 + 1, height - 1);
        for (uint32_t x = 0; x < next_width; x++) {
            const uint32_t x0 = std::min(x * 2, width - 1);
            const uint32_t x1 = std::min(x * 2 + 1, width - 1);
            const uint8_t *corners[] = {
                pixels + (size_t(y0) * width + x0) * 4, pixels + (size_t(y0) * width + x1) * 4,
                pixels + (size_t(y1) * width + x0) * 4, pixels + (size_t(y1) * width + x1) * 4,
            };
            uint8_t *destination = output + (size_t(y) * next_width + x) * 4;
            for (int channel = 0; channel < 4; channel++) {
                if (is_srgb && channel < 3) {
                    float sum = 0;
                    for (const uint8_t *corner : corners) {
                        sum += to_linear[corner[channel]];
                    }
                    destination[channel] = to_srgb[size_t(std::lround(sum / 4.0f * 4095.0f))];
                } else {
                    int sum = 0;
                    for (const uint8_t *corner : corners) {
                        sum += corner[channel];
                    }
                    destination[channel] = uint8_t((sum + 2) / 4);
                }
            }
        }
    }
}
