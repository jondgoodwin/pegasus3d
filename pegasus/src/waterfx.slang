// W441 (exploration): moving water for a garden, one custom pipeline with three looks, picked by the material's `kind`:
//   2 a falling sheet of water (a thin box standing on its base: the part's local x is across, y up from the base)
//   3 a pool's surface (a flat box; local x, z from where the fall lands, the origin)
//   4 mist (an ellipsoid, soft at its silhouette)
// Everything moves on the scene's time (frame.viewport.z) and is worked out per fragment from noise: no texture is read.
// The techniques are the usual ones for games' water, written here from their descriptions, not copied:
//  - a fall is noise stretched along the fall and scrolled down it at two or three speeds (the "scrolling texture on a sheet"
//    of most games' waterfalls; flow maps as in Vlachos, "Water Flow in Portal 2", SIGGRAPH 2010, are the same idea with the
//    direction painted), with churning foam at its foot;
//  - a pool is a normal made from two layers of scrolling value noise and rings spreading from the impact, shaded by
//    Schlick's Fresnel between a dark body and the sky it mirrors (the same terms water.slang uses for the sea);
//  - mist is a fog shell whose density falls to nothing where the surface turns edge-on to the eye, with slow noise;
//  - W714, a flowing pool (`flowing(speed:)`): its mesh's normal stream holds the direction of flow (partbuild's flowpack.cone), and
//    its ripples are 3-D noise taken from the place in the world, moved back along that direction by speed times time, as two
//    copies half a round apart that fade in and out so no reset shows (Vlachos, "Water Flow in Portal 2", SIGGRAPH 2010). The
//    place in the world, so that two pieces of one stream show no join, and a cascade needs no special case. No impact point:
//    no rings, foam, splash or calming with distance. The surface's own normal comes from the world position.
// The value noise is the usual hash lattice (as water.slang's, in turn after Inigo Quilez's article on noise).

import renderframe;

struct Params {
    float4 a;                      // rgb the water's body colour (linear), w the kind
    float4 b;                      // x cover (0..1), y speed, z time scale (0 freezes the water), w a pool's flow, m/s (0 still)
    float4 c;                      // a fall: x half width (m); a pool: xyz the impact point (local space)
};

[[vk::binding(0, 1)]] ConstantBuffer<Params> params;
[[vk::binding(1, 1)]] SamplerState unused;

struct VertexInput {
    float3 position : POSITION;
    float3 normal : NORMAL;
    float2 uv : TEXCOORD0;
};

struct VertexOutput {
    float4 position : SV_Position;
    float3 local : TEXCOORD0;
    float3 world : TEXCOORD1;
    float3 normal : TEXCOORD2;
    float3 flow : TEXCOORD3;       // a flowing pool: the direction of flow in the world (its mesh's normal stream)
};

[shader("vertex")]
VertexOutput vertexMain(VertexInput input, uint id : SV_VulkanInstanceID) {
    VertexOutput output;
    Instance inst = instances[id];
    float4 world = mul(inst.model, float4(input.position, 1.0));
    output.position = mul(frame.viewProjection, world);
    output.local = input.position;
    output.world = world.xyz;
    output.normal = worldNormal(inst.model, input.normal);
    output.flow = mul(inst.model, float4(input.normal, 0.0)).xyz;     // a direction, not a normal: the model's linear part
    return output;
}

float hash21(float2 p) {
    uint2 q = uint2(int2(p));
    q = q * 1664525u + 1013904223u;
    q.x += q.y * 1664525u;
    q.y += q.x * 1664525u;
    q ^= q >> 16u;
    q.x += q.y * 1664525u;
    q.y += q.x * 1664525u;
    q ^= q >> 16u;
    return float(q.x >> 8u) * (1.0 / 16777216.0);
}

float vnoise(float2 p) {
    float2 i = floor(p);
    float2 f = frac(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    return lerp(lerp(a, b, f.x), lerp(c, d, f.x), f.y);
}

float2 slope(float2 p) {
    float e = 0.1;
    return float2(vnoise(p + float2(e, 0.0)) - vnoise(p - float2(e, 0.0)),
                  vnoise(p + float2(0.0, e)) - vnoise(p - float2(0.0, e))) / (2.0 * e);
}

float foamLace(float2 p) {
    float2 w = float2(vnoise(p * 0.7 + 3.1), vnoise(p * 0.7 + 8.7)) - 0.5;
    float a = 1.0 - abs(2.0 * vnoise(p + w * 2.2) - 1.0);
    float b = 1.0 - abs(2.0 * vnoise(p * 2.3 + w * 3.0 + 5.0) - 1.0);
    return saturate(a * 0.65 + b * 0.35);
}

float4 premul(float3 color, float alpha) {
    return float4(color * alpha * frame.exposure.x, alpha);
}

float hash31(int3 p) {
    uint3 q = uint3(p) * 1664525u + 1013904223u;
    q.x += q.y * q.z;
    q.y += q.z * q.x;
    q.z += q.x * q.y;
    q ^= q >> 16u;
    q.x += q.y * q.z;
    return float(q.x >> 8u) * (1.0 / 16777216.0);
}

// The gradient of 3-D value noise at p (Quilez, "Value noise derivatives"), with cubic fades as vnoise's
float3 noiseGradient(float3 p) {
    int3 i = int3(floor(p));
    float3 f = frac(p);
    float3 u = f * f * (3.0 - 2.0 * f);
    float3 du = 6.0 * f * (1.0 - f);
    float a = hash31(i);
    float b = hash31(i + int3(1, 0, 0));
    float c = hash31(i + int3(0, 1, 0));
    float d = hash31(i + int3(1, 1, 0));
    float e = hash31(i + int3(0, 0, 1));
    float g = hash31(i + int3(1, 0, 1));
    float h = hash31(i + int3(0, 1, 1));
    float k = hash31(i + int3(1, 1, 1));
    float k1 = b - a, k2 = c - a, k3 = e - a, k4 = a - b - c + d, k5 = a - c - e + h, k6 = a - b - e + g;
    float k7 = -a + b + c - d + e - g - h + k;
    return du * float3(k1 + k4 * u.y + k6 * u.z + k7 * u.y * u.z,
                       k2 + k5 * u.z + k4 * u.x + k7 * u.z * u.x,
                       k3 + k6 * u.x + k5 * u.y + k7 * u.x * u.y);
}

// A flowing pool's ripples: the slope of the water's height at `world`, moving along `along` at `flow` m/s. Each of two copies
// lives for one round, starts somewhere new at its next and fades to nothing where it does, so only the other shows there
float3 flowSlope(float3 world, float3 along, float flow, float t) {
    static const float ROUND = 1.6;
    float3 sum = float3(0.0, 0.0, 0.0);
    float weights = 0.0;
    for (int k = 0; k < 2; k++) {
        float cycle = t / ROUND + 0.5 * float(k);
        float phase = frac(cycle);
        float w = 1.0 - abs(2.0 * phase - 1.0);
        int lap = int(floor(cycle));
        float3 start = 7.0 * float3(hash31(int3(lap, k, 1)), hash31(int3(lap, k, 2)), hash31(int3(lap, k, 3)));
        float3 q = world - along * (flow * phase * ROUND) + start;
        sum += w * (noiseGradient(q * 3.2) * 0.02 + noiseGradient(q * 9.0 + 11.0) * 0.01);
        weights += w * w;
    }
    return sum / sqrt(weights);          // two copies averaged would flatten the ripples where both are half there
}

[shader("fragment")]
float4 fragmentMain(VertexOutput input) : SV_Target {
    float t = frame.viewport.z * params.b.z;
    float kind = params.a.w;
    float cover = params.b.x;
    float speed = params.b.y;
    float3 body = params.a.rgb;
    float3 L = frame.lightDirection.xyz;
    float3 lightOn = frame.ambient.rgb + frame.lightColor.rgb * (max(L.y, 0.0) / RENDER_PI) * 0.35;
    float3 V = normalize(frame.cameraPosition.xyz - input.world);
    float3 p = input.local;

    if (kind < 3.0) {
        // ---- the fall ----
        // Streaks: noise squeezed across and long down the fall, three layers going down at different speeds
        float fall = t * speed;
        float s1 = vnoise(float2(p.x * 9.0, p.y * 0.55 + fall * 2.3));
        float s2 = vnoise(float2(p.x * 21.0 + 7.0, p.y * 1.2 + fall * 3.4));
        float s3 = vnoise(float2(p.x * 3.5 + 2.0, p.y * 0.28 + fall * 1.5));
        float dens = 0.42 * s1 + 0.33 * s2 + 0.25 * s3;
        float streak = smoothstep(0.30, 0.80, dens);
        // The sheet is thinner at its edges and ragged there
        float halfW = params.c.x;
        float edge = smoothstep(0.0, 0.18, halfW - abs(p.x) + 0.06 * (vnoise(float2(p.y * 3.0 + fall, 1.0)) - 0.5));
        float alpha = cover * edge * (0.28 + 0.72 * streak);
        float3 color = lerp(body, float3(0.92, 0.96, 0.98) * 0.9, streak * 0.8) * lightOn;
        // Foam at its foot: lace churning in the first third of a metre, thickening to the water
        float foot = smoothstep(0.55, 0.0, p.y);
        // the foot flares: the sheet widens over its last stretch (W446: the splash where it meets the pool)
        edge = max(edge, smoothstep(0.0, 0.18, halfW * (1.0 + 0.3 * foot) - abs(p.x)) * foot);
        if (foot > 0.0) {
            float lace = foamLace(float2(p.x * 9.0 - t * 0.7, p.y * 9.0 - t * 2.0));
            float foam = foot * smoothstep(0.25, 0.6, lace + foot * 0.45);
            color = lerp(color, float3(1.0, 1.0, 1.0) * lightOn * 1.1, foam);
            alpha = saturate(alpha + foam * 0.8 * edge);
        }
        return premul(color, alpha);
    }

    if (kind < 4.0 && params.b.w != 0.0) {
        // ---- a flowing pool (W714) ----
        float3 n0 = normalize(cross(ddx(input.world), ddy(input.world)));
        if (dot(n0, V) < 0.0) n0 = -n0;
        float3 g = flowSlope(input.world, normalize(input.flow), params.b.w, t);
        float3 n = normalize(n0 - 4.5 * (g - n0 * dot(g, n0)));
        float F = 0.02 + 0.98 * pow(1.0 - saturate(dot(n, V)), 5.0);
        float3 R = reflect(-V, n);
        float3 sky = frame.ambient.rgb * (1.2 + 0.5 * (1.0 - saturate(abs(R.y)))) * float3(0.85, 1.0, 0.9);
        float3 color = body * lightOn * (1.0 - F) + sky * F;
        float glint = pow(saturate(dot(n, normalize(L + V))), 400.0) * 3.0;
        color += frame.lightColor.rgb * glint / RENDER_PI;
        return premul(color, cover);
    }

    if (kind < 4.0) {
        // ---- the pool ----
        float2 xz = p.xz - params.c.xz;
        float r = length(xz);
        // Two layers of slow ripples and the rings spreading from where the fall lands
        // (W446: the ripples calm with distance from the impact point)
        float2 s = (slope(xz * 3.2 + float2(0.35, 0.2) * t * speed) * 0.02 + slope(xz * 9.0 - float2(0.4, 0.3) * t * speed + 11.0) * 0.01) * exp(-r * 0.7);
        float ring = cos(r * 17.0 - t * 4.5 * speed) * exp(-r * 1.5) * smoothstep(0.1, 0.5, r);
        float2 dir = xz / max(r, 0.001);
        s += dir * ring * 0.09;
        float3 n = normalize(float3(-s.x * 3.0, 1.0, -s.y * 3.0));
        float c = saturate(dot(n, V));
        float F = 0.02 + 0.98 * pow(1.0 - c, 5.0);
        // What it mirrors: the mist's grey-green overhead, a little brighter towards the horizon
        float3 R = reflect(-V, n);
        float3 sky = frame.ambient.rgb * (1.2 + 0.5 * (1.0 - saturate(abs(R.y)))) * float3(0.85, 1.0, 0.9);
        float3 color = body * lightOn * (1.0 - F) + sky * F;
        // Foam where the fall lands, torn into lace that drifts outward, and a few bright catches of light on the ripples
        float foamR = smoothstep(1.1, 0.2, r);
        float lace = foamLace(xz * 6.0 - dir * t * 0.5);
        float foam = foamR * smoothstep(0.30, 0.62, lace + foamR * 0.35);
        color = lerp(color, float3(1.0, 1.0, 1.0) * lightOn * 1.1, saturate(foam));
        // The splash ring: a standing bright foam annulus about 0.6 m out, and a ring spreading from the impact and fading
        float ph = frac(t * 0.5 * speed);
        float splash = smoothstep(0.09, 0.0, abs(r - (0.45 + 0.35 * ph))) * (1.0 - ph);
        float standing = smoothstep(0.1, 0.0, abs(r - 0.6)) * (0.5 + 0.5 * lace);
        color = lerp(color, float3(1.0, 1.0, 1.0) * lightOn * 1.2, saturate(splash * 0.8 + standing * 0.7));
        float glint = pow(saturate(dot(n, normalize(L + V))), 400.0) * 3.0;
        color += frame.lightColor.rgb * glint / RENDER_PI;
        return premul(color, cover);
    }

    // ---- mist ----
    float3 n = normalize(input.normal);
    // W446: a soft alpha shell, dense where the surface faces the eye, nothing at its silhouette, drifting
    float edge = pow(saturate(dot(n, V)), 0.8);
    float drift = vnoise(float2(p.x * 1.3 + t * 0.07, p.y * 1.3 - t * 0.05) + p.z * 0.9);
    float alpha = cover * edge * (0.6 + 0.4 * drift);
    return premul(lerp(body, float3(1.0, 1.0, 1.0), 0.35) * lightOn * 1.15, saturate(alpha));
}
