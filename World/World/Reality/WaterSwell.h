//
//  WaterSwell.h
//  World
//
//  The slow heave of the lake, shared by the water surface and whatever floats on it.
//

#pragma once

#include <metal_stdlib>

inline float swell(float2 p, float t)
{
    return 0.018 * metal::sin(metal::dot(p, float2(0.84, 0.62)) - t * 0.85)
         + 0.012 * metal::sin(metal::dot(p, float2(-0.86, 1.45)) - t * 1.10);
}
