// W567 (Sky 3), W751: up to four layers of cloud as a pass of their own: one full-screen draw at the far plane, drawn see-through
// (premultiplied, ALPHA_BLEND) over whatever the sky behind it is, tested against the scene's depth, so it is drawn behind nothing but
// the camera. The lowest layer is "puffy" (a port of the old browser's low cloud: a fractal warped by a second, shaded by a second
// density sample towards the sun, the silver lining, the horizon fade) and every other is "streaky" (its cirrus): names for the code,
// which no author writes. No wind and no shape morph: the same record gives the same picture every frame. The layers are blended
// front (the lowest) over back into one premultiplied result. A pixel costs, in octaves of noise: 18 for the puffy layer (9, twice)
// and 4 for each streaky one, so 22 for two layers and 30 for four.
// Left out: the old shader fades the stars by the cloud (this pass does not know the stars). cloudfx.cone's cloudDensityLow and
// cloudDensityHigh are the same functions in Cone (cloudcheck.cone checks them); keep the two in step.
// Group 0 is render's frame; group 1 the material's parameters (CloudRec's, packed by cloudfx.cone), and render's sampler (unused).
// Compiled by tools/shaders/shaders.py and embedded in cloudfx.cone.

import renderframe;

struct Layer {
    float4 shape;        // x height above the camera (m), y plane unit (m), z cover 0..1, w opacity
    float4 light;        // rgb: a white cloud's radiance in the layer from the sun and the moon, nits
    float4 tint;         // rgb: the layer's colour
};

struct Params {
    float4 sun;          // xyz towards the sun, unit length; w how many layers
    float4 ambient;      // rgb: the sky's ambient radiance, nits; w light scale
    float4 turn;         // x cosine and y sine of the turn of the patterns about up; z density
    Layer layers[4];     // the lowest first
};

[[vk::binding(0, 1)]] ConstantBuffer<Params> params;
[[vk::binding(1, 1)]] SamplerState unused;

struct VertexInput {
    float3 position : POSITION;
};

struct VertexOutput {
    float4 position : SV_Position;
    float2 ndc : TEXCOORD0;
};

// The plane's x and z are the screen's, at the far plane
[shader("vertex")]
VertexOutput vertexMain(VertexInput input, uint id : SV_VulkanInstanceID) {
    VertexOutput output;
    output.ndc = float2(input.position.x, input.position.z);
    output.position = float4(input.position.x, input.position.z, 0.9999995, 1.0);
    return output;
}

float hash21(int2 p) {
    uint x = uint(p.x) * 1597334677u ^ uint(p.y) * 3812015801u;
    x = (x ^ (x >> 16u)) * 2246822519u;
    x = (x ^ (x >> 13u)) * 3266489917u;
    x = x ^ (x >> 16u);
    return float(x >> 8u) * (1.0 / 16777216.0);
}

float vnoise(float2 p) {
    int2 i = int2(floor(p));
    float2 f = frac(p);
    f = f * f * (3.0 - 2.0 * f);
    return lerp(lerp(hash21(i), hash21(i + int2(1, 0)), f.x), lerp(hash21(i + int2(0, 1)), hash21(i + int2(1, 1)), f.x), f.y);
}

// A fractal of value noise: each octave twice as fine and half as strong
float fbm(float2 p, int octaves) {
    float sum = 0.0;
    float amp = 0.5;
    for (int i = 0; i < octaves; i++) {
        sum += amp * vnoise(p);
        p = p * 2.03 + float2(17.1, 9.2);
        amp *= 0.5;
    }
    return sum;
}

// The low layer's density at plane coordinates 'uv': a fractal warped by a second, thresholded to a soft edge; 'cover' 0 (none)
// to 1 (overcast)
float lowDensity(float2 uv, float cover) {
    float c1 = fbm(uv, 5);
    float c2 = fbm(uv * 3.7 + 1.7 * c1, 4);
    float n = 0.65 * c1 + 0.35 * c2;
    float t0 = 0.72 - 0.5 * cover;
    return smoothstep(t0, t0 + 0.16, n);
}

// The high layer's: stretched along x and thin
float highDensity(float2 uv, float cover) {
    float n = fbm(float2(uv.x * 0.35, uv.y * 1.4) + float2(31.0, 5.0), 4);
    float t0 = 0.74 - 0.5 * cover;
    return smoothstep(t0, t0 + 0.2, n);
}

// A plane point turned back by the record's turn of the patterns about up (x is the world's x, y its z)
float2 turned(float2 p) {
    return float2(p.x * params.turn.x - p.y * params.turn.y, p.x * params.turn.y + p.y * params.turn.x);
}

[shader("fragment")]
float4 fragmentMain(VertexOutput input) : SV_Target {
    // The direction this pixel looks in (the sky draw's way: where the ray crosses the far plane, or, with an oblique near plane
    // whose far "plane" tilts, the point where it crosses depth 0)
    float4 farPoint = mul(frame.inverseViewProjection, float4(input.ndc, 1.0, 1.0));
    float4 nearPoint = mul(frame.inverseViewProjection, float4(input.ndc, 0.0, 1.0));
    float3 farDir = farPoint.xyz / farPoint.w - frame.cameraPosition.xyz;
    float3 nearDir = nearPoint.xyz / nearPoint.w - frame.cameraPosition.xyz;
    float3 dir = normalize(farPoint.w > 0.0 ? farDir : nearDir);
    if (dir.y <= 0.005) { return float4(0.0, 0.0, 0.0, 0.0); }

    float density = params.turn.z;
    float3 sunDir = params.sun.xyz;
    float2 sunPlane = normalize(float2(sunDir.x, sunDir.z) + float2(0.0001, 0.0));
    float3 ambientC = params.ambient.rgb * 0.8;
    float cosSun = max(dot(dir, sunDir), 0.0);

    float3 color = float3(0.0, 0.0, 0.0);
    float through = 1.0;     // how much of what is behind the layers so far still shows
    int count = int(params.sun.w);
    for (int i = 0; i < count; i++) {
        Layer layer = params.layers[i];
        float cover = layer.shape.z;
        float3 light = layer.light.rgb * params.ambient.w;
        float2 plane = (frame.cameraPosition.xz + dir.xz * (layer.shape.x / dir.y)) / layer.shape.y;
        float3 layerColor;
        float layerAlpha;
        if (i == 0) {        // puffy
            float dens = lowDensity(turned(plane), cover);
            float towardSun = lowDensity(turned(plane + sunPlane * 0.03), cover);
            float shadow = saturate((towardSun - dens) * 2.0 + dens * 0.3);
            float3 lit = light * 0.95 + ambientC;
            float3 dark = ambientC * 0.5;
            layerColor = lerp(lit, dark, shadow) + light * (pow(1.0 - dens, 4.0) * pow(cosSun, 8.0) * 0.8);
            layerAlpha = saturate(dens * layer.shape.w * density) * smoothstep(0.0, 0.14, dir.y);
        } else {             // streaky
            float hd = highDensity(turned(plane), cover);
            layerColor = light + ambientC * 0.6;
            layerAlpha = saturate(hd * layer.shape.w * density) * smoothstep(0.0, 0.18, dir.y);
        }
        color += layerColor * layer.tint.rgb * (layerAlpha * through);
        through *= 1.0 - layerAlpha;
    }
    return float4(min(color * frame.exposure.x, 200.0), 1.0 - through);
}
