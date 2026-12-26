#version 440
// Lock screen material. The visual profile retains Rickky's glass tuning
// (see THIRD_PARTY.md). The two consumers share a fixed 1.5 px blur.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 outputColor;
layout(std140, binding = 0) uniform LockSurface {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 bounds;       // padded extent, unpadded extent
    vec4 backdrop;     // top left, texture extent in logical pixels
    vec4 profile;      // padding, radius, edge width, depth
    vec4 optics;       // separation, zoom, tint, highlight
    float dark;
    float showSource;
    float textContrast;
    float shadow;
    float vibrance;
    float noiseLevel;
    float softness;
};
layout(binding = 1) uniform sampler2D src;

const vec3 brightness = vec3(0.2126, 0.7152, 0.0722);
const vec3 reflection = vec3(0.96, 0.98, 1.0);

float boundary(vec2 corner, float radius) {
    float interior = min(0.0, max(corner.x, corner.y));
    return length(max(corner, vec2(0))) + interior - radius;
}

vec2 outward(vec2 local, vec2 corner) {
    vec2 quadrant = mix(vec2(-1), vec2(1), step(vec2(0), local));
    vec2 arc = max(corner, vec2(0));
    if (length(arc) > 0.0001) return quadrant * normalize(arc);
    return corner.x > corner.y ? vec2(quadrant.x, 0) : vec2(0, quadrant.y);
}

vec2 bend(float edge, vec2 normal) {
    float cube = edge * edge * edge;
    float slope = cube / pow(max(1.0 - cube * edge, 0.001), 0.75);
    vec3 surface = normalize(vec3(normal * min(7.0, slope), 1.0));
    vec3 ray = refract(vec3(0, 0, -1), surface, 1.0 / 1.5);
    return ray.xy / max(0.2, -ray.z) * profile.w * 1.35;
}

vec3 sampleAt(vec2 point) {
    // The largest tap spacing is 2.25 * sqrt(pi / 24) < 1 logical px.
    // Both lock surfaces therefore sample the same fractional mip level.
    vec2 uv = (point + backdrop.xy) / backdrop.zw;
    return textureLod(src, clamp(uv, 0.001, 0.999), 0.35).rgb;
}

vec3 filtered(vec2 center, vec2 shift, float spread) {
    float rotation = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    float separation = optics.x * 0.6;
    bool split = any(notEqual(shift, vec2(0))) && separation != 0.0;
    vec2 red = shift * (1.0 + separation);
    vec2 blue = shift * (1.0 - separation);
    vec3 sum = vec3(0);
    float total = 0.0;
    for (int tap = 0; tap < 24; ++tap) {
        float index = 0.5 + float(tap);
        float angle = index * 2.39996323 + rotation * 6.2831853;
        float distanceRatio = sqrt(index / 24.0);
        vec2 point = center + vec2(cos(angle), sin(angle)) * distanceRatio * spread;
        vec3 rgb = sampleAt(point + shift);
        if (split) {
            rgb.r = sampleAt(point + red).r;
            rgb.b = sampleAt(point + blue).b;
        }
        float weight = exp(-2.2 * distanceRatio * distanceRatio);
        total += weight;
        sum += rgb * weight;
    }
    return sum / total;
}

float noise(vec2 coord) {
    vec3 v = fract(coord.xyx * 0.1031);
    v += dot(v, v.yzx + 33.33);
    return fract((v.x + v.y) * v.z);
}

vec3 finishSurface(vec3 color, float depth, float band, float vertical, vec2 normal) {
    vec3 vivid = mix(vec3(dot(color, brightness)), color, vibrance);
    float boost = smoothstep(0.40, 0.85, dot(vivid, brightness));
    float tint = max(optics.z, textContrast * dark * 0.78 * boost);
    vec3 film = mix(vec3(1), vec3(0.09, 0.09, 0.10), dark);
    vec3 result = mix(vivid, film, tint) + mix(0.055, 0.020, dark);
    result += (1.0 - clamp(vertical, 0.0, 1.0)) * mix(0.040, 0.030, dark);
    result *= 1.0 - 0.12 * exp(-depth / 6.0) * clamp(normal.y, 0.0, 1.0);
    result *= 1.0 - 0.10 * exp(-depth / (band * 0.45));

    float incidence = dot(normal, normalize(vec2(-0.55, -0.83)));
    float light = pow(max(incidence, 0.0), 1.6) + 0.55 * pow(max(-incidence, 0.0), 2.2);
    float glow = exp(-depth / 1.1) * (0.18 + 0.78 * light)
               + exp(-depth / 5.0) * 0.10 * (0.30 + light);
    result += glow * (optics.w * mix(0.85, 1.0, dark)) * reflection;
    float ridge = (depth - band * 0.5) / (band * 0.2 + 1.0);
    result += exp(-ridge * ridge) * 0.07 * (0.35 + light) * optics.w * reflection;
    float grain = noise(gl_FragCoord.xy) + noise(gl_FragCoord.xy * 1.7 + 17.0) - 1.0;
    return clamp(result + grain * noiseLevel, 0.0, 1.0);
}

void main() {
    vec2 pixel = qt_TexCoord0 * bounds.xy;
    vec2 halfSize = bounds.zw * 0.5;
    vec2 local = pixel - profile.x - halfSize;
    float radius = min(profile.y, min(halfSize.x, halfSize.y));
    vec2 core = halfSize - radius;
    vec2 corner = abs(local) - core;
    float distanceToEdge = boundary(corner, radius);
    float coverage = clamp(0.5 - distanceToEdge / max(fwidth(distanceToEdge), 0.001), 0.0, 1.0);

    if (showSource > 0.5) {
        outputColor = texture(src, clamp((pixel + backdrop.xy) / backdrop.zw, 0.001, 0.999)) * coverage * qt_Opacity;
        return;
    }
    float alpha = coverage;
    if (coverage < 1.0) {
        float under = boundary(abs(local - vec2(0, 3)) - core, radius);
        alpha += 0.30 * shadow * (1.0 - smoothstep(-2.0, 9.0, under)) * (1.0 - coverage);
    }
    if (coverage == 0.0) {
        outputColor = vec4(0, 0, 0, alpha) * qt_Opacity;
        return;
    }

    float depth = max(0.0, -distanceToEdge);
    float band = max(profile.z, 1.0) * 1.45;
    vec2 normal = outward(local, corner);
    vec2 shift = bend(1.0 - clamp(depth / band, 0.0, 1.0), normal);
    vec2 center = vec2(pixel.x, local.y * (1.0 - optics.y * 1.5) + profile.x + halfSize.y);
    float spread = max(0.5, softness * mix(0.45, 1.0, smoothstep(0.0, band, depth))) * 1.5;
    vec3 color = filtered(center, shift, spread);
    color = finishSurface(color, depth, band, (local.y + halfSize.y) / bounds.w, normal);
    outputColor = vec4(color * coverage, alpha) * qt_Opacity;
}
