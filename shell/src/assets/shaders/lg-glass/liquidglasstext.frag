#version 440
// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (1-common/components/shaders/liquidglasstext.frag).
// Adapted for Quickintosh on 2026-12-27.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4  qt_Matrix;
    float qt_Opacity;
    vec2  size;
    float refractThickness;
    float refractIOR;
    float refractScale;
    float chromaStrength;
    float sdfRange;
    float solidMode;
    float fallbackMode;
    float fallbackOpacity;
    vec4  tint;
    vec2  uvOffset;
    vec2  uvScale;
    float specStrength;
};

layout(binding = 1) uniform sampler2D backdrop;
layout(binding = 2) uniform sampler2D sdfTex;
layout(binding = 3) uniform sampler2D maskTex;

vec3 glyphSDFAndNormal(vec2 uv) {
    vec4 s = texture(sdfTex, uv);
    float d = (s.b - 0.5) * 2.0 * sdfRange;
    vec2  n = s.rg * 2.0 - vec2(1.0);
    float l = length(n);
    n = l > 1e-4 ? n / l : vec2(0.0, -1.0);
    return vec3(d, n);
}

vec3 sampleBackdrop(vec2 localUV) {
    vec2 wpUV = clamp(uvOffset + localUV * uvScale, vec2(0.0), vec2(1.0));
    return texture(backdrop, wpUV).rgb;
}

vec3 edgeSpec(vec2 ndir, float depthPx) {
    if (specStrength <= 0.0) return vec3(0.0);
    float rim = 1.0 - smoothstep(0.0, 4.0, max(depthPx, 0.0));
    rim = rim * rim;
    vec2 keyDir = normalize(vec2(-0.55, 0.83));
    float align = dot(ndir, keyDir);
    float facing = 0.7 + 0.3 * (align * 0.5 + 0.5);
    float I = rim * facing * specStrength * 0.32;
    return vec3(1.0, 0.985, 0.96) * I;
}

void main() {
    vec2 uv = qt_TexCoord0;
    vec3 dn = glyphSDFAndNormal(uv);
    float d = dn.x;
    vec2 ndir = dn.yz;
    float depthPx = -d;

    float mask = texture(maskTex, uv).a;
    if (mask <= 0.001) {
        fragColor = vec4(0.0);
        return;
    }

    if (solidMode > 0.5) {
        vec3 col = tint.rgb + edgeSpec(ndir, depthPx);
        fragColor = vec4(col * mask, mask) * qt_Opacity;
        return;
    }

    if (fallbackMode > 0.5) {
        float a = mask * fallbackOpacity;
        vec3 col = tint.rgb + edgeSpec(ndir, depthPx);
        fragColor = vec4(col * a, a) * qt_Opacity;
        return;
    }

    vec3 col;
    bool canRefract = refractThickness > 0.0;
    vec3 tintColor = tint.rgb;
    float tintAlpha = tint.a;

    if (!canRefract || depthPx >= refractThickness || depthPx <= 0.0) {
        col = sampleBackdrop(uv);
        col = mix(col, tintColor, tintAlpha);
    } else {
        float t = clamp(depthPx / refractThickness, 0.0, 1.0);
        float sinThetaI = (1.0 - t) * (1.0 - t);
        float thetaI = asin(clamp(sinThetaI, 0.0, 1.0));
        float sinThetaT = sinThetaI / refractIOR;
        float thetaT = asin(clamp(sinThetaT, 0.0, 1.0));
        float edgeMag = tan(thetaI - thetaT);

        vec2 displacePx = -ndir * edgeMag * refractScale;
        vec2 displaceUV = displacePx / size;

        float edgeWeight = 1.0 - t;
        float chromaPx = chromaStrength * refractThickness * 0.35 * edgeWeight;
        vec2 chromaUV = -ndir * chromaPx / size;

        col.r = sampleBackdrop(uv + displaceUV + chromaUV).r;
        col.g = sampleBackdrop(uv + displaceUV).g;
        col.b = sampleBackdrop(uv + displaceUV - chromaUV).b;

        col = mix(col, tintColor, tintAlpha);
    }

    col += edgeSpec(ndir, depthPx);
    fragColor = vec4(col * mask, mask) * qt_Opacity;
}
