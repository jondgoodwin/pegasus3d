// W567 (Sky 3): the island's two layers of cloud as a pass of their own: one full-screen draw at the far plane, drawn see-through
// (premultiplied, ALPHA_BLEND) over whatever the sky behind it is, tested against the scene's depth, so it is drawn behind nothing but
// the camera. A port of the cloud parts of the old browser's skyshader.slang (hash21, vnoise, fbm, lowDensity, highDensity, the plane
// intersection, the shading by a second density sample towards the sun, the silver lining, the horizon fade), STATIC: no wind (the
// plane's coordinates are the camera's and the ray's alone, so walking under the clouds still gives parallax) and no shape morph (the
// circles each octave was carried round are gone), so the same record gives the same picture every frame. The island's shader blends
// the two layers inside the sky draw, lerp(lerp(sky, high, ha), low, la); here the same result is one premultiplied blend,
//   rgb = low * la + (1 - la) * ha * high,  alpha = 1 - (1 - la) * (1 - ha).
// Left out: the old shader fades the stars by the cloud (this pass does not know the stars). cloudfx.cone's cloudDensityLow and
// cloudDensityHigh are the same functions in Cone (cloudcheck.cone checks them); keep the two in step.
// Group 0 is render's frame; group 1 the material's parameters (CloudRec's, packed by cloudfx.cone), and render's sampler (unused).
// Compiled by tools/shaders/shaders.py and embedded in cloudfx.cone.

import renderframe;

struct Params {
    float4 layers;       // x low layer's height (m), y its plane unit (m), z high layer's height, w its unit
    float4 covers;       // x low layer's cover 0..1, y high layer's, z density, w light scale
    float4 sun;          // xyz towards the sun, unit length; w the low layer's opacity
    float4 lowLight;     // rgb: a white cloud's radiance in the low layer from the sun and the moon, nits; w the higher layer's opacity
    float4 ambient;      // rgb: the sky's ambient radiance, nits
    float4 highLight;    // rgb: the same radiance in the higher layer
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

    float density = params.covers.z;
    float3 sunDir = params.sun.xyz;
    float2 sunPlane = normalize(float2(sunDir.x, sunDir.z) + float2(0.0001, 0.0));
    float3 ambientC = params.ambient.rgb * 0.8;
    float3 light = params.lowLight.rgb * params.covers.w;

    // The low layer
    float2 plane = (frame.cameraPosition.xz + dir.xz * (params.layers.x / dir.y)) / params.layers.y;
    float dens = lowDensity(plane, params.covers.x);
    float towardSun = lowDensity(plane + sunPlane * 0.03, params.covers.x);
    float shadow = saturate((towardSun - dens) * 2.0 + dens * 0.3);
    float cosSun = max(dot(dir, sunDir), 0.0);
    float3 lit = light * 0.95 + ambientC;
    float3 dark = ambientC * 0.5;
    float3 lowColor = lerp(lit, dark, shadow) + light * (pow(1.0 - dens, 4.0) * pow(cosSun, 8.0) * 0.8);
    float lowAlpha = saturate(dens * params.sun.w * density) * smoothstep(0.0, 0.14, dir.y);

    // The high layer
    float2 hp = (frame.cameraPosition.xz + dir.xz * (params.layers.z / dir.y)) / params.layers.w;
    float hd = highDensity(hp, params.covers.y);
    float3 highColor = params.highLight.rgb * params.covers.w + ambientC * 0.6;
    float highAlpha = saturate(hd * params.lowLight.w * density) * smoothstep(0.0, 0.18, dir.y);

    float3 color = lowColor * lowAlpha + highColor * (highAlpha * (1.0 - lowAlpha));
    float alpha = 1.0 - (1.0 - lowAlpha) * (1.0 - highAlpha);
    return float4(min(color * frame.exposure.x, 200.0), alpha);
}
