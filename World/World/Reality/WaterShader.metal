//
//  WaterShader.metal
//  World
//
//  Lake surface. Everything is computed from world position: `water_surface.usdz` is authored Z-up,
//  so its model space has the water plane in XY. The previous version treated model Y as up, which
//  slid the waves sideways and froze the depth gradient at one value.
//
//  Textures bound by `WaterMaterial`:
//    base_color  lake_reflection  panorama of the far bank and sky, captured from the lake's centre
//    normal      water_normal     tileable ripples (three.js waternormals, MIT)
//    custom      lake_map         distance to the shoreline, baked in Blender with the terrain
//    emissive    simulated ripples: slope (rg), foam (b), height (a); see `WaterRipples.swift`
//    specular    the fish on the line, drawn from the player's eye; see `UnderwaterView.swift`
//
//  The surface stays opaque. RealityKit gives a surface shader no access to the scene behind it, so
//  shallows are painted from `lake_map`, and a fish below the surface comes in as a texture.
//

#include <RealityKit/RealityKit.h>
#include <metal_stdlib>
#include "WaterSwell.h"

using namespace metal;

namespace {

constexpr sampler tiled(coord::normalized, address::repeat, filter::linear, mip_filter::linear, max_anisotropy(8));
constexpr sampler clamped(coord::normalized, address::clamp_to_edge, filter::linear);
constexpr sampler panorama(coord::normalized, s_address::repeat, t_address::clamp_to_edge, filter::linear, mip_filter::linear);

constant float2 lakeCenter = float2(0.0, -12.0);
constant float bankRadius = 33.0;
// Horizontal direction towards the sun, from `EnvironmentSceneBuilder.sunAzimuthDegrees`.
constant float2 sunAcross = float2(-0.707, 0.707);

// Must match `WaterRipples.origin` and `.size`.
constant float2 rippleOrigin = float2(-16.0, -37.0);
constant float rippleSize = 32.0;

/// Follows a mirrored ray to the bank, then looks that point up in the panorama. Slightly blurred: the
/// panorama is a still image, and its leaf edges would stand out in moving water.
inline half3 reflectedBank(texture2d<half> panoramaMap, float2 p, float3 mirrored)
{
    float2 origin = p - lakeCenter;
    float a = max(dot(mirrored.xz, mirrored.xz), 1e-4);
    float b = dot(origin, mirrored.xz);
    float c = min(dot(origin, origin) - bankRadius * bankRadius, -1.0);
    float3 hit = float3(origin.x, 0.0, origin.y) + mirrored * ((-b + sqrt(b * b - a * c)) / a);
    float longitude = atan2(hit.x, -hit.z);
    float latitude = atan2(hit.y, length(hit.xz));
    float2 uv = float2(longitude / (2.0 * M_PI_F) + 0.5, 1.0 - sqrt(saturate(latitude / M_PI_2_F)));
    return panoramaMap.sample(panorama, uv, level(2.2)).rgb;
}

inline float2 ripple(texture2d<half> map, float2 p, float2 drift, float t)
{
    return float2(realitykit::unpack_normal(map.sample(tiled, p + drift * t).rgb).xy);
}

/// Follows the line of sight down to the fish, bent by the ripples, and returns its light with the
/// colour and contrast the water takes away. Alpha is how much of it gets through.
inline half4 belowSurface(texture2d<half> map, float4x4 worldToView, float3 position, float3 view, float2 slope, float4 look)
{
    if (look.x <= 0.0) { return half4(0.0h); }
    float3 down = refract(-view, normalize(float3(slope.x * 0.16, 1.0, slope.y * 0.16)), 0.75);
    float path = look.x / max(-down.y, 0.3);
    float3 seen = (worldToView * float4(position + down * path, 1.0)).xyz;
    float2 uv = 0.5 + 0.5 * float2(seen.x, -seen.y) / (-seen.z * look.zw);
    if (any(uv < 0.0) || any(uv > 1.0)) { return half4(0.0h); }
    half4 fish = map.sample(clamped, uv);
    half clarity = half(0.92 * exp(-0.42 * path));
    return half4(fish.rgb * half3(exp(-path * float3(0.75, 0.17, 0.11))), fish.a) * clarity;
}

}

[[visible]]
void waterGeometryModifier(realitykit::geometry_parameters params)
{
    float3 position = params.geometry().world_position();
    params.geometry().set_world_position_offset(float3(0.0, swell(position.xz, params.uniforms().time()), 0.0));
}

[[visible]]
void waterSurfaceShader(realitykit::surface_parameters params)
{
    auto surf = params.surface();
    auto geo = params.geometry();
    auto tex = params.textures();
    float t = params.uniforms().time();

    float3 position = geo.world_position();
    float4x4 worldToView = params.uniforms().world_to_view();
    float3x3 rotation = float3x3(worldToView[0].xyz, worldToView[1].xyz, worldToView[2].xyz);
    float3 eye = -(transpose(rotation) * worldToView[3].xyz);
    float3 toEye = eye - position;
    float range = length(toEye);
    float3 view = toEye / range;

    // Ripples: three scales drifting apart. They flatten with distance, where a pixel covers many
    // of them and unfiltered detail would turn into the old blotchy pattern.
    float2 p = position.xz;
    float2 slope = ripple(tex.normal(), p * 0.090, float2(0.010, 0.014), t) * 0.55
                 + ripple(tex.normal(), p.yx * 0.23, float2(-0.021, 0.012), t) * 0.50
                 + ripple(tex.normal(), p * 0.61, float2(0.034, -0.027), t) * 0.35;
    slope *= 0.30 / (1.0 + range * 0.045);
    // Small chop, which gives the water near the player its texture.
    slope += ripple(tex.normal(), p.yx * 1.45, float2(0.06, 0.045), t) * 0.16 / (1.0 + range * 0.16);

    // Waves made by the hook and the fish.
    float2 rippleUV = (p - rippleOrigin) / rippleSize;
    float4 made = all(rippleUV > 0.0) && all(rippleUV < 1.0) ? float4(tex.emissive_color().sample(clamped, rippleUV)) : float4(0.0);
    slope += clamp(-made.rg, -0.35, 0.35);
    float3 normal = normalize(float3(slope.x, 1.0, slope.y));

    // Depth colour from the baked shoreline distance (metres).
    half2 map = tex.custom().sample(clamped, float2((p.x + 50.0) / 100.0, (p.y + 44.0) / 64.0)).rg;
    float shore = map.r < 0.98h ? float(map.r) * 8.0 : float(map.g) * 32.0;
    half3 sandy = half3(0.27, 0.36, 0.24);
    half3 teal = half3(0.019, 0.198, 0.223);
    half3 deep = half3(0.0055, 0.084, 0.128);
    half3 body = mix(sandy, teal, half(smoothstep(0.1, 2.6, shore)));
    body = mix(body, deep, half(smoothstep(2.6, 13.0, shore)));
    // Light scatters out of wave faces turned to the sun. Looking steeply down there is hardly any
    // reflection, so this is what gives the water near the player its shape.
    body *= half(clamp(1.0 + 3.2 * dot(slope, sunAcross), 0.62, 1.9));

    // Reflection. A single mirrored ray per pixel lands on either a dark tree or the bright sky, and
    // the ripples turned that into hard-edged blotches. Waves too small to see spread it along the
    // line of sight, so average a few rays that tip towards and away from the viewer.
    float2 away = -normalize(view.xz + float2(1e-5));
    float spread = 0.042 * min(1.0, view.y * 3.0 + 0.25);
    half3 reflection = half3(0.0h);
    for (int i = 0; i < 4; i++) {
        float offset = float(i) - 1.5;
        float2 tipped = slope + away * offset * spread;
        float3 mirrored = reflect(-view, normalize(float3(tipped.x, 1.0, tipped.y)));
        mirrored.y = abs(mirrored.y) + 0.004;
        reflection += reflectedBank(tex.base_color(), p, mirrored) * (abs(offset) < 1.0 ? 0.3125h : 0.1875h);
    }
    reflection = max(mix(half3(dot(reflection, half3(0.30h, 0.59h, 0.11h))), reflection, 1.25h), 0.0h);

    float facing = saturate(dot(normalize(mix(normal, float3(0.0, 1.0, 0.0), 0.4)), view));
    half fresnel = half(min(0.03 + 0.97 * pow(1.0 - facing, 4.0), 0.85));

    // A thin, broken line of foam that laps at the waterline.
    float lap = shore + 0.10 * sin(t * 0.9 + p.x * 1.3) + 0.35 * (slope.x + slope.y);
    half foam = half(smoothstep(0.42, 0.06, lap) * 0.32);

    // Churned water: broken up by the ripple map so it doesn't read as a white disc.
    float froth = ripple(tex.normal(), p * 1.9, float2(0.05, 0.03), t).x + ripple(tex.normal(), p.yx * 3.1, float2(-0.04, 0.06), t).y;
    foam = max(foam, half(smoothstep(0.25, 0.95, made.b + froth * 0.55) * saturate(made.b * 2.0) * 0.85));

    half4 below = belowSurface(tex.specular(), worldToView, position, view, slope, params.uniforms().custom_parameter());

    // The ripples only bend the reflection above. Handing them to RealityKit's own lighting as well
    // makes the sun switch on and off per ripple, which shows up as hard-edged blotches.
    surf.set_normal(float3(0.0, 0.0, 1.0));
    surf.set_base_color(mix(body * (1.0h - fresnel) * (1.0h - below.a), half3(0.75, 0.80, 0.78), foam));
    surf.set_emissive_color((reflection * fresnel + below.rgb * (1.0h - fresnel)) * (1.0h - foam));
    surf.set_roughness(1.0h);
    surf.set_specular(0.0h);
    surf.set_metallic(0.0h);
}
