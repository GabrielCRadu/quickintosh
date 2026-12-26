#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 pixel;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 extent;
    vec2 illumination;
    float rounding;
    float band;
    vec4 fillTint;
    vec4 reflection;
} rim;

void main()
{
    // One logical pixel around the rounded rectangle is reserved for coverage.
    vec2 halfCanvas = rim.extent + 1.0;
    vec2 sampleAt = qt_TexCoord0 * (2.0 * halfCanvas) - halfCanvas;
    vec2 inset = rim.extent - rim.rounding;
    vec2 delta = sampleAt - clamp(sampleAt, -inset, inset);
    vec2 margins = rim.extent - abs(sampleAt);
    float depth = min(margins.x, margins.y);
    float span = 100.0 * rim.band;

    // Straight sides use the nearest axis. Only the corner arcs need a length.
    vec2 normal = margins.x < margins.y ? vec2(1, 0) : vec2(0, 1);
    if (delta.x != 0.0 && delta.y != 0.0) {
        float radial = length(delta);
        depth = rim.rounding - radial;
        normal = delta / radial;
    }
    float coverage = 1.0 - smoothstep(0.0, 1.0, -depth);
    pixel = vec4(rim.fillTint.rgb * rim.fillTint.a, rim.fillTint.a) * coverage;
    if (abs(depth) < span && dot(rim.illumination, rim.illumination) > 0.0) {
        float t = (span - abs(depth)) / span;
        float phase = t * t * (3.0 - 2.0 * t);
        float strength = 1.0 - cos(1.57079632679 * phase);
        float alignment = abs(dot(normalize(normal), normalize(rim.illumination)));
        // Specular light adds radiance without making a translucent plate opaque.
        pixel.rgb += rim.reflection.rgb * rim.reflection.a * alignment * strength * coverage;
    }
    pixel *= rim.qt_Opacity;
}
