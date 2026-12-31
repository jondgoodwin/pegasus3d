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
//  - W714, a flowing pool (`flowing(speed:)`): its mesh is packed by partbuild's flowpack.cone (the direction of flow and, in its
//    length, how steep the water is; uv the metres across from the middle and half the width), and its ripples are 3-D noise
//    taken from the place in the world, moved back along that direction by speed times time, as two copies half a round apart
//    that fade in and out so no reset shows (Vlachos, "Water Flow in Portal 2", SIGGRAPH 2010). The place in the world, so that
//    two pieces of one stream show no join, and a cascade needs no special case. No impact point: no rings, splash or calming
//    with distance. The surface's own normal comes from the world position. W715, its looks: two sizes of ripple with narrow
//    crests and wide troughs, faster mid-stream and rougher the faster it flows; the sky's own colour (render's environment) and
//    the sun's glint; dark and less see-through in the middle, clear and fading at the edges; lace foam where it is steep; fine
//    detail fading where a ripple nears a pixel.
// The value noise is the usual hash lattice (as water.slang's, in turn after Inigo Quilez's article on noise).

import renderframe;

struct Params {
    float4 a;                      // rgb the water's body colour (linear), w the kind
    float4 b;                      // x cover (0..1), y speed, z time scale (0 freezes the water), w a pool's flow, m/s (0 still)
    float4 c;                      // a fall: x half width (m); a pool: xyz the impact point (local space)
};

[[vk::binding(0, 1)]] ConstantBuffer<Params> params;
[[vk::binding(1, 1)]] SamplerState unused;
// Group 2 is render's environment (pbr.slang's): a flowing pool mirrors its prefiltered sky
[[vk::binding(2, 2)]] TextureCube specularCube;
[[vk::binding(4, 2)]] SamplerState environmentSampler;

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
    float3 stream : TEXCOORD4;     // a flowing pool: metres across from the middle, half the width, how steep (0 to 1)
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
    float3 along = normalize(input.normal);
    output.flow = mul(inst.model, float4(along, 0.0)).xyz;            // a direction, not a normal: the model's linear part
    output.stream = float3(input.uv, max(length(input.normal) - 1.0, 0.0));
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

// 3-D value noise at p with cubic fades as vnoise's: x the value, yzw its gradient (Quilez, "Value noise derivatives")
float4 noiseAndGradient(float3 p) {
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
    float value = a + k1 * u.x + k2 * u.y + k3 * u.z + k4 * u.x * u.y + k5 * u.y * u.z + k6 * u.z * u.x + k7 * u.x * u.y * u.z;
    float3 gradient = du * float3(k1 + k4 * u.y + k6 * u.z + k7 * u.y * u.z,
                                  k2 + k5 * u.z + k4 * u.x + k7 * u.z * u.x,
                                  k3 + k6 * u.x + k5 * u.y + k7 * u.x * u.y);
    return float4(value, gradient);
}

// ---- A flowing pool: a brook (W714, its looks W715). The numbers two places share and the main ones to tune are named here ----

// The speed in m/s under which the water is nearly smooth, and the one at which it is as rough as it gets
static const float SMOOTH_SPEED = 0.1, ROUGH_SPEED = 1.1;
// The two sizes of ripple: noise cells a metre, the height in metres, how fast it runs against the water, how long one copy lives (s)
static const float BIG_CELLS = 2.3, BIG_HEIGHT = 0.026, BIG_PACE = 1.0, BIG_ROUND = 1.9;
static const float SMALL_CELLS = 6.5, SMALL_HEIGHT = 0.009, SMALL_PACE = 1.55, SMALL_ROUND = 1.15;
// The steepness (the sine of the slope) at which foam begins and at which it covers
static const float FOAM_FROM = 0.05, FOAM_FULL = 0.32;
// The foam's two sizes of lace, noise cells a metre, and the metres between the samples that draw it out along the flow
static const float FOAM_CELLS = 9.0, FOAM_FINE_CELLS = 23.0, FOAM_STREAK = 0.05;
// The lace's mean over the water: what its contrast is stretched about, and what stands for it where it is too fine to see
static const float FOAM_MEAN = 0.7;
// How much further the small ripples are tilted for the sun's glint than for everything else
static const float GLINT_BREAK = 5.0;

// One copy's place in the water and its share: it lives for `round` seconds, starts somewhere new at its next and fades to
// nothing where it does, so only the other (half a round apart) shows there (Vlachos, "Water Flow in Portal 2", SIGGRAPH 2010)
float3 carried(float3 world, float3 along, float speed, float t, float round, int k, out float share) {
    float cycle = t / round + 0.5 * float(k);
    float phase = frac(cycle);
    share = 1.0 - abs(2.0 * phase - 1.0);
    int lap = int(floor(cycle));
    float3 start = 7.0 * float3(hash31(int3(lap, k, 1)), hash31(int3(lap, k, 2)), hash31(int3(lap, k, 3)));
    return world - along * (speed * phase * round) + start;
}

// The slope of one size of ripple at `world`: narrow crests and wide troughs (the height is the square of a soft ridge
// running where the noise crosses its middle), carried along `along` at `speed`
float3 rippleSlope(float3 world, float3 along, float speed, float t, float cells, float height, float round) {
    float3 sum = float3(0.0, 0.0, 0.0);
    float weights = 0.0;
    for (int k = 0; k < 2; k++) {
        float share;
        float3 q = carried(world, along, speed, t, round, k, share);
        float4 n = noiseAndGradient(q * cells);
        float u = 2.0 * n.x - 1.0;
        float s = sqrt(u * u + 0.015);
        float ridge = max(1.0 - s, 0.0);
        sum += share * (-4.0 * ridge * u / s) * n.yzw;
        weights += share * share;
    }
    return sum * (cells * height / sqrt(weights));   // two copies averaged would flatten the ripples where both are half there
}

// Foam as lace, 0 to 1: the soft ridges of two sizes of noise, carried with the water and drawn out into streaks along the
// flow (the mean of samples a little apart along it)
float foamAt(float3 world, float3 along, float speed, float t) {
    float sum = 0.0;
    float weights = 0.0;
    for (int k = 0; k < 2; k++) {
        float share;
        float3 q = carried(world, along, speed, t, BIG_ROUND, k, share);
        float coarse = 0.0;                                           // only the coarse lace is drawn out: the fine would double
        for (int j = 0; j < 3; j++) {
            coarse += (1.0 - abs(2.0 * noiseAndGradient((q + along * (FOAM_STREAK * float(j))) * FOAM_CELLS).x - 1.0)) / 3.0;
        }
        float fine = 1.0 - abs(2.0 * noiseAndGradient(q * FOAM_FINE_CELLS + 7.0).x - 1.0);
        sum += share * (coarse * 0.65 + fine * 0.35 - FOAM_MEAN);
        weights += share * share;
    }
    return saturate(FOAM_MEAN + 1.3 * sum / sqrt(weights));   // the contrast the samples' mean took away
}

// The water of a brook at one point. `across` is metres from the middle and `half` half the width (0 for a closed section),
// `steep` how steep the water is there or was just upstream; premultiplied, as every water
float4 brook(VertexOutput input, float t, float3 body, float cover, float3 L, float3 lightOn, float3 V) {
    float3 n0 = normalize(cross(ddx(input.world), ddy(input.world)));
    if (dot(n0, V) < 0.0) n0 = -n0;
    float3 along = normalize(input.flow);
    float across = input.stream.x, half = input.stream.y, steep = input.stream.z;
    float a = half > 0.0 ? saturate(abs(across) / half) : 0.0;
    float mid = 1.0 - a * a;                                          // 1 mid-stream, 0 at the edges
    float speed = params.b.w * (0.65 + 0.5 * mid);                    // the middle runs faster than the edges
    // The metres of water a pixel covers: fine detail fades as it nears that size, so far water neither sparkles nor crawls
    float pixel = sqrt(length(ddx(input.world)) * length(ddy(input.world)));
    float far = smoothstep(0.02, 0.12, pixel);
    float rough = lerp(0.12, 1.0, smoothstep(SMOOTH_SPEED, ROUGH_SPEED, abs(params.b.w)));
    float bigFade = 1.0 - smoothstep(0.35 / BIG_CELLS, 0.9 / BIG_CELLS, pixel);
    float smallFade = 1.0 - smoothstep(0.2 / SMALL_CELLS, 0.6 / SMALL_CELLS, pixel);
    float3 g = float3(0.0, 0.0, 0.0);                                 // the slope the two sizes of ripple give
    float3 fine = float3(0.0, 0.0, 0.0);                              // and the small ripples' share of it, for the glint
    if (bigFade > 0.0) g = bigFade * rippleSlope(input.world, along, speed * BIG_PACE, t, BIG_CELLS, BIG_HEIGHT, BIG_ROUND);
    if (smallFade > 0.0) fine = smallFade * rippleSlope(input.world + 11.0, along, speed * SMALL_PACE, t, SMALL_CELLS, SMALL_HEIGHT, SMALL_ROUND);
    g = (g + fine) * rough;
    fine *= rough;
    float3 n = normalize(n0 - (g - n0 * dot(g, n0)));

    // The sky's own colour, from the environment made of it (the lower half of a reflection is mirrored: the banks are not there)
    float nv = saturate(dot(n, V));
    float F = min(0.03 + 0.97 * pow(1.0 - nv, 4.0), 0.7);             // Schlick's, a little raised: the sky shows from a walker's height
    F = lerp(F, max(F, 0.3), far);                                    // far water is in effect rough and reflects more
    float3 R = reflect(-V, n);
    R.y = abs(R.y) + 0.03;
    float3 sky = specularCube.SampleLevel(environmentSampler, normalize(R), lerp(0.6, 2.5, far)).rgb * frame.viewport.w;

    // Deeper in the middle: darker and less see-through there, clear at the edges, which fade and do not cut
    float3 deep = body * lightOn * lerp(1.0, 0.75, mid);
    float cloudy = saturate(cover * lerp(0.75, 1.3, mid));
    float alpha = cloudy + F * (1.0 - cloudy);
    float3 color = deep * cloudy * (1.0 - F) + sky * F;

    // Foam where the water tilts steeply and below a step, torn into lace
    float amount = smoothstep(FOAM_FROM, FOAM_FULL, steep);
    float foam = 0.0;
    if (amount > 0.0) {
        float lace = lerp(foamAt(input.world, along, speed, t), FOAM_MEAN, far);
        foam = smoothstep(0.95 - 0.55 * amount, 1.3 - 0.45 * amount, lace) * saturate(amount * 4.0);
        float3 white = float3(0.9, 0.93, 0.93) * (frame.ambient.rgb + frame.lightColor.rgb * (max(L.y, 0.0) / RENDER_PI));
        float covers = foam * (0.45 + 0.35 * amount);                 // part see-through: the water shows in it
        color = lerp(color, white, covers);
        alpha = lerp(alpha, 1.0, covers);
    }

    // The sun's glint off the ripples, broader and fainter far off
    float3 tilt = g + (GLINT_BREAK - 1.0) * fine;                     // the small ripples tilted further, so the sun's patch breaks into sparks
    float3 steeper = normalize(n0 - (tilt - n0 * dot(tilt, n0)));
    float glint = pow(saturate(dot(steeper, normalize(L + V))), lerp(1800.0, 120.0, far)) * lerp(1.2, 0.5, far);
    color += frame.lightColor.rgb * (glint * (1.0 - foam) * step(0.0, L.y) / RENDER_PI);

    float edge = half > 0.0 ? 1.0 - smoothstep(0.8, 1.0, a) : 1.0;
    return float4(color * edge * frame.exposure.x, alpha * edge);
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
        return brook(input, t, body, cover, L, lightOn, V);           // ---- a flowing pool (W714, W715) ----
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
