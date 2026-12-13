#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
void weave(uint8_t *pixels, int width, int height, int form, int palette, float time,
           float yaw, float tilt, float scale, float fold, float twist, float light, float shift, int seed, int quality);
void island(uint8_t *pixels, int w, int h, float yaw, float pitch, float zoom, float time,
            int season, int progress, int garden, int accent, float *anchors);
#ifdef __cplusplus
}
#endif
