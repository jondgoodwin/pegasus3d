// A demo, not for merging: the pillars of space.cone as gas to fly into, not a solid shell. A box is drawn round each pillar and
// the line of sight walked through it. 'gas' holds, for every cell of the box, the colour of the nearest skin (from Hubble's photograph) and the signed
// distance to it. From afar the skin is thick, so it looks as the photograph does; within some light-years it thins,
// and what astronomers describe shows: a thin glowing skin, then cold dark gas in clumps and threads, and newborn stars deep in it. (Karim and others
// 2023, arXiv 2309.14637. Where each clump, thread and star stands is made up.)

import renderframe;

struct Params {
    float4 lo;                     // xyz the box's low corner in the pillars' units, w a cell's size
    float4 dims;                   // xyz cells each way, w the slices to a row of the picture
    float4 pic;                    // xy the picture's size, z how high from the box's floor the pillar thins away, w how many newborn stars
    float4 stars[5];               // xyz a newborn star's place, w its strength
};

[[vk::binding(0, 1)]] ConstantBuffer<Params> params;
[[vk::binding(1, 1)]] Texture2D gas;
[[vk::binding(2, 1)]] Texture2D noise;
[[vk::binding(3, 1)]] SamplerState smooth;

struct VertexInput {
    float3 position : POSITION;
    float3 normal : NORMAL;
    float2 uv : TEXCOORD0;
};

struct VertexOutput {
    float4 position : SV_Position;
    float3 at : TEXCOORD0;                          // on the box, in the pillars' units
    nointerpolation float3 eye : TEXCOORD1;         // the eye, in the same
};

[shader("vertex")]
VertexOutput vertexMain(VertexInput input, uint id : SV_VulkanInstanceID) {
    VertexOutput output;
    float4x4 m = instances[id].model;               // its scale alone counts: its place is only for the renderer's drawing order,
    float3 middle = instances[id].tint.xyz;         // and the box's own is here
    float3 grown = float3(m[0][0], m[1][1], m[2][2]);
    output.position = mul(frame.viewProjection, float4(middle + input.position * grown, 1.0));
    float3 wide = params.dims.xyz * params.lo.w;
    float3 e = (frame.cameraPosition.xyz - middle) / grown;
    output.at = params.lo.xyz + (input.position + 0.5) * wide;
    output.eye = params.lo.xyz + (e + 0.5) * wide;
    return output;
}

// The nearest skin's colour, and the distance to it (inside below 0)
float4 cellAt(float3 p) {
    float3 d = params.dims.xyz;
    float3 q = clamp((p - params.lo.xyz) / params.lo.w, 0.5, d - 0.5);
    float z = q.z - 0.5;
    float z0 = floor(z);
    float z1 = min(z0 + 1.0, d.z - 1.0);
    float cols = params.dims.w;
    float2 a = float2(fmod(z0, cols), floor(z0 / cols)) * d.xy + q.xy;
    float2 b = float2(fmod(z1, cols), floor(z1 / cols)) * d.xy + q.xy;
    float4 v = lerp(gas.SampleLevel(smooth, a / params.pic.xy, 0.0), gas.SampleLevel(smooth, b / params.pic.xy, 0.0), z - z0);
    v.a = (v.a * 2.0 - 1.0) * 4.0;                  // (4 units: the furthest distance the picture holds)
    return v;
}

// Repeating noise, 64 cells a side: cloud, threads, fine cloud, clumps
float4 noiseAt(float3 p) {
    float3 q = frac(p / 64.0) * 64.0;
    float z0 = floor(q.z);
    float z1 = z0 < 63.0 ? z0 + 1.0 : 0.0;
    float2 a = float2(fmod(z0, 8.0), floor(z0 / 8.0)) * 66.0 + 1.5 + q.xy;
    float2 b = float2(fmod(z1, 8.0), floor(z1 / 8.0)) * 66.0 + 1.5 + q.xy;
    return lerp(noise.SampleLevel(smooth, a / 528.0, 0.0), noise.SampleLevel(smooth, b / 528.0, 0.0), q.z - z0);
}

// How thick the clumps are, from the noise at a place
float clumpOf(float4 n, float fine) { return smoothstep(0.56, 0.84, n.a + (fine - 0.5) * 0.35); }

[shader("fragment")]
float4 fragmentMain(VertexOutput input) : SV_Target {
    float3 ro = input.eye;
    float3 rd = input.at - ro;
    float end = length(rd);
    rd /= end;
    float3 lo = params.lo.xyz;
    float3 hi = lo + params.dims.xyz * params.lo.w;
    float3 inv = 1.0 / (select(abs(rd) < 1e-6, float3(1e-6), rd));
    float3 e = min((lo - ro) * inv, (hi - ro) * inv);
    float start = max(max(e.x, max(e.y, e.z)), 0.0);
    float speck = frac(52.9829189 * frac(dot(input.position.xy, float2(0.06711056, 0.00583715))));
    float t = start + lerp(0.13, 0.3, 1.0 - smoothstep(5.0, 24.0, start)) * speck;
    float brush = 99.0;                             // the nearest the sight comes to the skin, and where
    float3 by = ro;
    float T = 1.0;
    float3 C = 0.0;
    int count = int(params.pic.w);
    float drift = frame.viewport.z * 0.05;
    for (int i = 0; i < 90 && t < end && T > 0.02; i++) {
        float3 p = ro + rd * t;
        float4 g = cellAt(p);
        if (g.a < brush) { brush = g.a; by = p; }
        if (g.a > 1.3) { t += max((g.a - 0.9) * 0.7, 0.2); continue; }
        float near = 1.0 - smoothstep(5.0, 24.0, t);
        float4 n = noiseAt(p * 5.3 + float3(0.0, drift, 0.0));
        float fine = near > 0.01 && g.a < 0.9 ? noiseAt(p.yzx * 19.0 + 11.0).b : 0.5;
        float foot = 1.0 - smoothstep(lo.y + 0.5, lo.y + params.pic.z, p.y);        // the pillars go on down; here they thin away
        float s = g.a + 5.5 * foot * foot + ((n.r - 0.5) * 1.1 + (fine - 0.5) * 0.4) * lerp(0.22, 1.0, near);
        float dt = lerp(0.13, clamp(0.19 + t * 0.022, 0.19, 0.6), near);
        float in_ = smoothstep(0.2, -0.2, s);
        float deep = max(-s, 0.0);
        // from afar all skin; near, a thin bright skin over clumps and threads
        float thread = n.g * n.g * (0.3 + 1.2 * fine);
        float clump = clumpOf(n, fine);
        float lumps = 0.03 + 2.2 * thread + 9.0 * clump;
        float thick = lerp(8.0 * in_, in_ * (2.1 * exp(-deep * 1.6) + 0.10 + 0.62 * lumps * smoothstep(0.1, 1.2, deep)), near);
        float3 lit = g.rgb * lerp(1.0, exp(-deep * 0.8) * (0.55 + 1.1 * n.r) * (1.0 - 0.75 * clump), near) + near * (float3(0.006, 0.003, 0.006) + thread * float3(0.030, 0.012, 0.010));
        // the glow of the newborn stars in the gas round them, and the lit and shaded sides of its clumps
        if (near > 0.01) {
            float3 way = float3(0.0, 1.0, 0.0);     // to the newborn star that shines most here, or up, where the hot stars outside are
            float most = 0.02;
            float shone = 0.0;
            for (int k = 0; k < count; k++) {
                float3 o = params.stars[k].xyz - p;
                float two = dot(o, o);
                float far = sqrt(two);
                float shine = params.stars[k].w * exp(-far * 0.55) / (0.30 + two);
                shone += shine;
                if (shine > most) { most = shine; way = o / far; }
                // the star itself, where the sight passes it
                float along = dot(o, rd);
                if (along >= 0.0 && along < dt) {
                    float off = length(o - rd * along);
                    C += T * near * params.stars[k].w * (float3(1.0, 0.80, 0.55) * 7.0 * exp(-off * off * 260.0) + float3(1.0, 0.40, 0.16) * 1.1 * exp(-off * 6.0) + float3(1.0, 0.25, 0.10) * 0.07 * exp(-off * 1.6));
                }
            }
            if (thick > 0.02) {
                float4 toward = noiseAt((p + way * 0.55) * 5.3 + float3(0.0, drift, 0.0));
                float rim = clamp(1.0 + 1.7 * (n.a - toward.a) + 0.9 * (n.g - toward.g), 0.18, 2.6);
                shone *= 0.62;                      // never brighter than embers: this is a dark place
                lit = rim * (lit + near * float3(0.42, 0.105, 0.030) * shone / (1.0 + shone));
            }
        }
        thick *= 1.0 - 0.96 * foot;
        // gas boiling off the skin
        float mist = pow(1.0 - foot, 5.0) * (1.0 - in_) * exp(-max(s, 0.0) * 3.2) * lerp(0.10, 0.32, near) * (0.3 + n.r);
        float gone = exp(-(thick + mist) * dt);
        float3 color = (lit * thick + (g.rgb * 0.5 + float3(0.02, 0.10, 0.095)) * mist) / max(thick + mist, 1e-4);
        C += T * (1.0 - gone) * color;
        T *= gone;
        t += dt;
    }
    // the glow round a pillar: gas the hot stars' light drives off it, thinning outward
    float halo = saturate(1.0 - max(brush, 0.0) / 3.3);
    float up = saturate((by.y - lo.y) / (hi.y - 3.6 - lo.y));
    halo *= halo * pow(smoothstep(lo.y + 0.5, lo.y + params.pic.z * 1.15, by.y), 6.0) * lerp(0.16, 0.85, up * up) * (0.35 + 1.1 * noiseAt(by * 5.3).r);
    C += T * halo * float3(0.034, 0.105, 0.098) * lerp(1.0, 0.4, 1.0 - smoothstep(3.0, 14.0, start));
    return float4(C * frame.exposure.x, 1.0 - T);
}
