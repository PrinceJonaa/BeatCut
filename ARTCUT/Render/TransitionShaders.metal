// TransitionShaders.metal
// ARTCUT — Render Layer (WF-005)
//
// Metal shaders for video transitions.

#include <metal_stdlib>
using namespace metal;

// MARK: - Passthrough

kernel void passthrough(
    texture2d<float, access::read> input [[texture(0)]],
    texture2d<float, access::write> output [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= output.get_width() || gid.y >= output.get_height()) return;
    float4 color = input.read(gid);
    output.write(color, gid);
}

// MARK: - Cross Dissolve
// Alpha-blends input1 and input2 based on progress.

kernel void crossDissolve(
    texture2d<float, access::read> input1   [[texture(0)]],
    texture2d<float, access::write> output  [[texture(1)]],
    texture2d<float, access::read> input2   [[texture(2)]],
    constant float &progress                [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= output.get_width() || gid.y >= output.get_height()) return;

    float4 color1 = input1.read(gid);
    float4 color2 = input2.read(gid);

    float t = clamp(progress, 0.0f, 1.0f);
    float4 blended = mix(color1, color2, t);
    output.write(blended, gid);
}

// MARK: - Flash
// White flash transition with ease-in-out curve.
// Progress 0→0.5: fade to white. Progress 0.5→1.0: fade from white to input2.

kernel void flash(
    texture2d<float, access::read> input1   [[texture(0)]],
    texture2d<float, access::write> output  [[texture(1)]],
    texture2d<float, access::read> input2   [[texture(2)]],
    constant float &progress                [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= output.get_width() || gid.y >= output.get_height()) return;

    float t = clamp(progress, 0.0f, 1.0f);

    // Ease-in-out (smoothstep)
    float eased = t * t * (3.0f - 2.0f * t);

    // Flash intensity peaks at midpoint
    float flashIntensity = 1.0f - abs(eased * 2.0f - 1.0f);

    float4 color1 = input1.read(gid);
    float4 color2 = input2.read(gid);
    float4 white  = float4(1.0f, 1.0f, 1.0f, 1.0f);

    // Before midpoint: blend input1 toward white
    // After midpoint:  blend white toward input2
    float4 base;
    if (eased < 0.5f) {
        base = mix(color1, color2, eased * 2.0f);
    } else {
        base = mix(color1, color2, (eased - 0.5f) * 2.0f + 0.5f);
    }

    float4 result = mix(base, white, flashIntensity);
    output.write(result, gid);
}

// MARK: - Blur Push
// Directional horizontal blur with a push/slide transition.
// Input1 slides out to the left while input2 slides in from the right.
// Both receive a motion blur proportional to transition speed.

kernel void blurPush(
    texture2d<float, access::read> input1   [[texture(0)]],
    texture2d<float, access::write> output  [[texture(1)]],
    texture2d<float, access::read> input2   [[texture(2)]],
    constant float &progress                [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    uint w = output.get_width();
    uint h = output.get_height();
    if (gid.x >= w || gid.y >= h) return;

    float t = clamp(progress, 0.0f, 1.0f);

    // Ease-in-out for smoother motion
    float eased = t * t * (3.0f - 2.0f * t);

    // Horizontal offset in pixels
    float offset = eased * float(w);

    // Blur radius peaks in the middle of the transition
    float blurAmount = sin(t * 3.14159265f) * 20.0f;
    int blurRadius = int(blurAmount);
    int sampleCount = max(blurRadius * 2 + 1, 1);

    float4 accum = float4(0.0f);
    float weightSum = 0.0f;

    for (int i = -blurRadius; i <= blurRadius; i++) {
        float weight = 1.0f - float(abs(i)) / float(blurRadius + 1);

        // Source coordinate with blur offset
        float srcX = float(gid.x) + float(i);

        // Determine which texture to sample based on position + offset
        float posInComposite = srcX + offset;

        float4 sample;
        if (posInComposite < float(w)) {
            // Sample from input1 (sliding out)
            int readX = clamp(int(posInComposite), 0, int(w) - 1);
            sample = input1.read(uint2(uint(readX), gid.y));
        } else {
            // Sample from input2 (sliding in)
            int readX = clamp(int(posInComposite) - int(w), 0, int(w) - 1);
            sample = input2.read(uint2(uint(readX), gid.y));
        }

        accum += sample * weight;
        weightSum += weight;
    }

    float4 result = accum / weightSum;
    output.write(result, gid);
}
