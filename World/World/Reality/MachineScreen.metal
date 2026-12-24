//
//  MachineScreen.metal
//  World
//
//  The picture on the hidden catch's screen: a wire mesh rolling like the lake, with the code that
//  "plays" it typed over the top. `custom` holds the lettering from `machine_art.py` in the asset repo:
//  code (r), the number (g), a soft halo around both (b).
//

#include <RealityKit/RealityKit.h>
#include <metal_stdlib>

using namespace metal;

namespace {

constexpr sampler lettering(coord::normalized, address::clamp_to_zero, filter::linear, mip_filter::linear);

inline float noise(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }

inline float meshHeight(float2 p, float t)
{
    return 0.34 * sin(p.x * 1.5 + t * 0.7) * cos(p.y * 1.1 - t * 0.5)
         + 0.20 * sin(p.x * 2.9 - p.y * 1.7 + t * 1.3)
         + 0.07 * sin(p.y * 6.1 + t * 2.4);
}

/// Brightness of the mesh along one line of sight. Nearer waves hide the ones behind them.
inline float wireMesh(float2 screen, float t)
{
    float3 eye = float3(0.0, 1.35, 0.0);
    float3 ray = normalize(float3(screen.x * 1.15, screen.y * 0.95 - 0.42, 1.25));
    float reach = 0.7, step = 0.11;
    for (int i = 0; i < 44; i++) {
        float3 p = eye + ray * reach;
        float above = p.y - meshHeight(p.xz, t);
        if (above < 0.0) {
            reach += above / max(-ray.y + 0.35, 0.2);
            float2 hit = (eye + ray * reach).xz * 7.0;
            float2 fromLine = 0.5 - abs(fract(hit) - 0.5);
            float width = 0.045 + 0.022 * reach;
            float line = 1.0 - smoothstep(width * 0.4, width * 1.4, min(fromLine.x, fromLine.y));
            return line * exp(-0.16 * reach);
        }
        reach += step;
        step *= 1.035;
    }
    return 0.0;
}

}

[[visible]]
void machineScreenShader(realitykit::surface_parameters params)
{
    float2 uv = params.geometry().uv0();
    float t = params.uniforms().time();

    // Water got in: now and then a few lines of the picture slip sideways.
    float row = floor(uv.y * 34.0);
    float slip = step(0.93, noise(float2(row, floor(t * 11.0)))) * step(0.55, noise(float2(floor(t * 2.3), 3.0)));
    uv.x += slip * 0.09 * (noise(float2(row, t)) - 0.5);

    float mesh = wireMesh(uv * 2.0 - 1.0, t);
    half3 letters = params.textures().custom().sample(lettering, float2(uv.x, 1.0 - uv.y)).rgb;
    // The code types itself out, waits, and starts over.
    float typed = saturate(fract(t / 9.0) * 2.4);
    half code = letters.r * half(step(uv.x, typed * 1.02));

    half3 picture = half3(0.010h, 0.012h, 0.018h) + half3(0.92h, 0.96h, 1.0h) * half(mesh) * (1.0h - 0.95h * saturate(letters.b * 2.4h));
    picture = mix(picture, half3(1.0h, 0.80h, 0.22h), code);
    picture = mix(picture, half3(1.0h), letters.g);

    float scan = 0.86 + 0.14 * sin(uv.y * 520.0);
    float roll = 1.0 + 0.35 * exp(-60.0 * abs(fract(uv.y + t * 0.13) - 0.5));
    float2 edge = abs(uv * 2.0 - 1.0);
    float corners = 1.0 - 0.55 * pow(max(edge.x, edge.y), 6.0);
    float light = scan * roll * corners * (0.96 + 0.04 * sin(t * 57.0)) * 1.7;

    auto surf = params.surface();
    surf.set_base_color(half3(0.01h));
    surf.set_emissive_color(picture * half(light));
    surf.set_roughness(0.22h);
    surf.set_metallic(0.0h);
}
