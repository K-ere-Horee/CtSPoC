//
//  WaterRipples.metal
//  World
//
//  Wave equation on a square patch of the lake, stepped by `WaterRipples`.
//

#include <metal_stdlib>

using namespace metal;

struct RippleDrop {
    float2 cell;
    float radius;
    float push;
    float foam;
};

// state: r height, g previous height, b foam
kernel void rippleStep(texture2d<float, access::read> state [[texture(0)]],
                       texture2d<float, access::write> next [[texture(1)]],
                       constant RippleDrop *drops [[buffer(0)]],
                       constant uint &dropCount [[buffer(1)]],
                       uint2 cell [[thread_position_in_grid]])
{
    uint2 last = uint2(state.get_width() - 1, state.get_height() - 1);
    float4 here = state.read(cell);
    float west = state.read(uint2(max(cell.x, 1u) - 1, cell.y)).r;
    float east = state.read(uint2(min(cell.x + 1, last.x), cell.y)).r;
    float north = state.read(uint2(cell.x, max(cell.y, 1u) - 1)).r;
    float south = state.read(uint2(cell.x, min(cell.y + 1, last.y))).r;

    float height = 2.0 * here.r - here.g + 0.16 * (west + east + north + south - 4.0 * here.r);
    float foam = here.b * 0.986;
    for (uint i = 0; i < dropCount; ++i) {
        float2 offset = (float2(cell) - drops[i].cell) / drops[i].radius;
        float falloff = exp(-dot(offset, offset));
        height += drops[i].push * falloff;
        foam = max(foam, drops[i].foam * falloff);
    }

    // Calm the rim so waves leave the patch instead of bouncing off its edge.
    float2 rim = min(float2(cell), float2(last - cell)) / 24.0;
    height *= 0.984 * saturate(0.9 + 0.1 * min(rim.x, rim.y));
    next.write(float4(clamp(height, -0.4, 0.4), here.r, foam, 0.0), cell);
}

// What the water shader reads: r,g slope towards +x and +z, b foam, a height
kernel void rippleSurface(texture2d<float, access::read> state [[texture(0)]],
                          texture2d<float, access::write> surface [[texture(1)]],
                          constant float &cellSize [[buffer(0)]],
                          uint2 cell [[thread_position_in_grid]])
{
    uint2 last = uint2(state.get_width() - 1, state.get_height() - 1);
    float west = state.read(uint2(max(cell.x, 1u) - 1, cell.y)).r;
    float east = state.read(uint2(min(cell.x + 1, last.x), cell.y)).r;
    float north = state.read(uint2(cell.x, max(cell.y, 1u) - 1)).r;
    float south = state.read(uint2(cell.x, min(cell.y + 1, last.y))).r;
    float4 here = state.read(cell);
    surface.write(float4((east - west) / (2.0 * cellSize), (south - north) / (2.0 * cellSize), here.b, here.r), cell);
}
