//
//  EnvironmentShader.metal
//  World
//
//  World space only: the USDZ meshes are Z-up.
//

#include <RealityKit/RealityKit.h>
#include <metal_stdlib>
#include "WaterSwell.h"

using namespace metal;

namespace {

constexpr sampler tiled(coord::normalized, address::repeat, filter::linear, mip_filter::linear, max_anisotropy(4));
constexpr sampler leaves(coord::normalized, address::repeat, filter::linear, mip_filter::linear);

inline float hash21(float2 p)
{
    return fract(sin(dot(p, float2(12.9898, 78.233))) * 43758.5453);
}

inline float3 cameraPosition(float4x4 worldToView)
{
    float3x3 rotation = float3x3(worldToView[0].xyz, worldToView[1].xyz, worldToView[2].xyz);
    return -(transpose(rotation) * worldToView[3].xyz);
}

inline float hazeAmount(float distance)
{
    return 0.62 * (1.0 - exp(-max(distance - 26.0, 0.0) * 0.0105));
}

/// Must match `EnvironmentSceneBuilder`'s sun.
constant float3 sunDirection = float3(-0.557, 0.616, 0.557);
constant half3 sunColor = half3(2.35, 2.15, 1.70);
constant half3 skyColor = half3(0.62, 0.74, 0.80);

constant half3 hazeColor = half3(0.50, 0.73, 0.88);

inline half3 saturated(half3 color, half amount)
{
    return max(mix(half3(dot(color, half3(0.30h, 0.59h, 0.11h))), color, amount), 0.0h);
}

inline half cloudLight(float2 position, float time)
{
    float2 p = position * 0.052 + float2(time * 0.022, time * 0.013);
    float cover = sin(p.x + 1.7 * sin(p.y * 0.9)) * sin(p.y * 1.3 + 1.4 * sin(p.x * 0.7 + 2.0));
    return half(1.0 - 0.5 * smoothstep(0.05, 0.60, cover));
}

inline void applyLit(realitykit::surface_parameters params, half3 color, half fill)
{
    auto surf = params.surface();
    float3 eye = cameraPosition(params.uniforms().world_to_view());
    half haze = half(hazeAmount(distance(eye, params.geometry().world_position())));
    surf.set_base_color(color * (1.0h - haze));
    surf.set_emissive_color(color * fill * (1.0h - haze) + hazeColor * haze);
    surf.set_metallic(0.0h);
    surf.set_roughness(0.95h);
    surf.set_specular(0.15h);
}

}

/// Rounded: the position's last digits change as the camera moves.
static float plantSeed(float2 base) { return hash21(round(base * 1000.0) * 0.001); }

/// custom_parameter: x = sway, w = 1 for floating plants.
[[visible]]
void foliageGeometryModifier(realitykit::geometry_parameters params)
{
    auto geo = params.geometry();
    float3 base = params.uniforms().model_to_world()[3].xyz;
    float3 position = geo.world_position();
    float height = max(position.y - base.y, 0.0);
    float t = params.uniforms().time();
    float phase = plantSeed(base.xz) * 6.2832;
    float strength = params.uniforms().custom_parameter().x * height;

    float gust = 0.65 + 0.35 * sin(t * 0.37 + base.x * 0.08);
    float sway = sin(t * 1.25 + phase) * 0.7 + sin(t * 2.9 + phase * 1.7 + position.x * 1.6) * 0.3;
    float flutter = sin(t * 4.1 + dot(position, float3(3.1, 2.3, 2.7))) * 0.25;
    float3 offset = float3((sway + flutter) * gust, 0.0, (sway * 0.45 - flutter) * gust) * strength;
    offset.y = swell(position.xz, t) * params.uniforms().custom_parameter().w;
    geo.set_world_position_offset(offset);
}

[[visible]]
void foliageSurfaceShader(realitykit::surface_parameters params)
{
    float2 uv = params.geometry().uv0();
    uv.y = 1.0 - uv.y;
    half4 texel = params.textures().base_color().sample(leaves, uv);
    if (texel.a < 0.38h) { discard_fragment(); }   // `opacityThreshold` has no effect on unlit materials

    auto geo = params.geometry();
    float3 base = params.uniforms().model_to_world()[3].xyz;
    float3 position = geo.world_position();
    float3 normal = normalize(geo.normal());
    // RealityKit flips the normal on back faces; undo it.
    float4 plant = params.uniforms().custom_parameter();
    float3 outward = plant.y < 0.5 ? float3(0.0, 1.0, 0.0)
        : position - base - (plant.z > 0.5 ? params.uniforms().model_to_world()[2].xyz * 5.0 : float3(0.0, position.y - base.y, 0.0));
    if (dot(normal, outward) < 0.0) { normal = -normal; }
    half sun = half(saturate(dot(normal, sunDirection) * 0.62 + 0.38));
    half sky = half(0.62 + 0.38 * normal.y);
    float3 arm = position - base;
    float open01 = saturate(length(arm.xz) * 0.62 + arm.y * 0.045);
    half open = half(mix(1.0, open01, plant.y));
    half clouds = cloudLight(base.xz, params.uniforms().time());
    half3 light = sunColor * clouds * sun * sun * (0.25h + 0.75h * open) + skyColor * sky * (0.45h + 0.55h * open);

    float seed = plantSeed(base.xz);
    half3 tint = mix(half3(0.84, 0.94, 0.92), half3(1.16, 1.06, 0.88), half(seed));
    half4 kind = half4(plant);
    half leaf = smoothstep(0.0h, 0.04h, texel.g - texel.r);
    half3 crown = mix(half3(0.70, 0.94, 1.02), kind.z > 0.5h ? half3(1.36, 1.16, 0.74) : half3(1.16, 1.08, 0.82), half(seed));
    crown = mix(crown, half3(2.25, 1.28, 0.44), kind.z * half(step(0.67, plantSeed(base.zx + 4.3))));
    tint = mix(tint, crown, kind.y * leaf);
    float3 eye = cameraPosition(params.uniforms().world_to_view());
    half haze = half(hazeAmount(distance(eye, position)));
    params.surface().set_emissive_color(mix(saturated(texel.rgb * tint * light, 1.22h), hazeColor, haze));
}

[[visible]]
void rockSurfaceShader(realitykit::surface_parameters params)
{
    float2 uv = params.geometry().uv0();
    uv.y = 1.0 - uv.y;
    applyLit(params, params.textures().base_color().sample(tiled, uv).rgb, 0.10h);
}

[[visible]]
void groundSurfaceShader(realitykit::surface_parameters params)
{
    float2 uv = params.geometry().uv0();
    uv.y = 1.0 - uv.y;
    float3 position = params.geometry().world_position();
    half3 macro = params.textures().base_color().sample(tiled, uv).rgb;
    half fine = params.textures().custom().sample(tiled, position.xz * 0.42).r;
    half coarse = params.textures().custom().sample(tiled, position.zx * 0.11 + 0.37).r;
    half patches = params.textures().custom().sample(tiled, position.xz * 0.013 + 0.11).r;
    half3 meadow = mix(half3(0.80, 0.98, 0.72), half3(1.22, 1.08, 0.74), smoothstep(0.35h, 0.65h, patches));
    half3 color = saturated(macro * meadow, 1.15h) * (0.35h + 1.3h * mix(fine, coarse, 0.4h));

    float2 cell = floor(position.xz * 2.4);
    float seed = hash21(cell);
    float2 centre = (cell + 0.2 + 0.6 * float2(hash21(cell + 7.1), hash21(cell + 3.7))) / 2.4;
    float range = distance(cameraPosition(params.uniforms().world_to_view()), position);
    float flower = step(0.80, seed) * smoothstep(0.075, 0.045, distance(position.xz, centre))
        * smoothstep(60.0, 35.0, range) * smoothstep(0.42, 0.55, float(patches)) * step(float(macro.r) * 1.05, float(macro.g));
    half3 petals = seed > 0.93 ? half3(0.95, 0.80, 0.25) : half3(0.95, 0.93, 0.90);
    color = mix(color, petals, half(flower));

    applyLit(params, color * cloudLight(position.xz, params.uniforms().time()), 0.04h);
}
