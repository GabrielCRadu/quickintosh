#version 440
// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (1-common/components/shaders/glyph_sdf.frag).
// Adapted for Quickintosh on 2026-12-27.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4  qt_Matrix;
    float qt_Opacity;
    vec2  size;
    vec2  texel;
    float sdfRange;
    float fastSDF;
    float rampScale;
    float gradStepPx;
};

layout(binding = 1) uniform sampler2D src;

void main() {
    vec2 uv = qt_TexCoord0;
    vec4 s = texture(src, uv);

    float dPx;
    vec2  nrm;
    float coverage;

    if (fastSDF < 0.5) {
        coverage = s.a;
        float inside = coverage > 0.5 ? 1.0 : 0.0;
        vec2 nearestUV = s.rg;
        bool haveSeed = s.b > 0.5;
        vec2 toEdgePx = (uv - nearestUV) * size;
        float distPx = haveSeed ? length(toEdgePx) : sdfRange;
        vec2 dir = distPx > 1e-4 ? normalize(toEdgePx) : vec2(0.0, -1.0);
        nrm = (inside > 0.5) ? -dir : dir;
        dPx = (inside > 0.5) ? -distPx : distPx;
    } else {
        float c = s.a;
        coverage = c;
        dPx = (0.5 - c) * rampScale;
        vec2 o = texel * max(gradStepPx, 1.0);
        float tl = texture(src, uv + vec2(-o.x, -o.y)).a;
        float tc = texture(src, uv + vec2( 0.0, -o.y)).a;
        float tr = texture(src, uv + vec2( o.x, -o.y)).a;
        float ml = texture(src, uv + vec2(-o.x,  0.0)).a;
        float mr = texture(src, uv + vec2( o.x,  0.0)).a;
        float bl = texture(src, uv + vec2(-o.x,  o.y)).a;
        float bc = texture(src, uv + vec2( 0.0,  o.y)).a;
        float br = texture(src, uv + vec2( o.x,  o.y)).a;
        float cx = (tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl);
        float cy = (bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr);
        vec2 g = vec2(-cx, -cy);
        nrm = length(g) > 1e-3 ? normalize(g) : vec2(0.0, -1.0);
    }

    float packedD = 0.5 + clamp(dPx / max(sdfRange, 1.0), -1.0, 1.0) * 0.5;
    vec2 packedN = nrm * 0.5 + vec2(0.5);
    fragColor = vec4(packedN, packedD, coverage);
}
