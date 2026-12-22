// W526: a panel's picture (a KitSurface's texture, or any GPU image) drawn on a part's surface by its UVs, unlit: the screen glows, so the
// colour is the texel (linear light) times the brightness, with no light or shadow on it and no exposure (the exposure scales scene lux, and
// a screen is shown as drawn; the exposure would turn it black). The part's mesh gives the UVs (v runs down the
// picture, as the picture's rows do); `brightness` scales it (1: the picture as it was drawn). The texture is the material's one
// texture, read with the renderer's own sampler (trilinear, anisotropic), so the picture's mips keep it steady at a distance.

import renderframe;

struct Params {
    float4 look;                   // x brightness
};

[[vk::binding(0, 1)]] ConstantBuffer<Params> params;
[[vk::binding(1, 1)]] Texture2D<float4> picture;
[[vk::binding(2, 1)]] SamplerState picSampler;

struct VertexInput {
    float3 position : POSITION;
    float3 normal : NORMAL;
    float2 uv : TEXCOORD0;
};

struct VertexOutput {
    float4 position : SV_Position;
    float2 uv : TEXCOORD0;
};

[shader("vertex")]
VertexOutput vertexMain(VertexInput input, uint id : SV_VulkanInstanceID) {
    VertexOutput output;
    Instance inst = instances[id];
    output.position = mul(frame.viewProjection, mul(inst.model, float4(input.position, 1.0)));
    output.uv = input.uv;
    return output;
}

// The picture holds premultiplied colour (VectorRenderer's), so the colour goes out as it is, with the alpha beside it
[shader("fragment")]
float4 fragmentMain(VertexOutput input) : SV_Target {
    float4 t = picture.Sample(picSampler, input.uv);
    return float4(t.rgb * params.look.x, t.a);
}
