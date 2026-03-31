// TransitionShaders.metal
// ARTCUT — Render Layer (WF-005)
//
// Metal shaders for video transitions.

#include <metal_stdlib>
using namespace metal;

// TODO: Implement transition shaders
// - blur_push
// - match_cut
// - whip_pan
// - flash
// - cross_dissolve

kernel void passthrough(
    texture2d<float, access::read> input [[texture(0)]],
    texture2d<float, access::write> output [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    float4 color = input.read(gid);
    output.write(color, gid);
}
