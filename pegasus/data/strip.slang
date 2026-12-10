// The browser's compose pass (W319, src/strip.cone): one textured rectangle, the viewport saying where. Rebuild:
//   slangc data/strip.slang -target spirv -fvk-use-entrypoint-name -o data/strip.spv
[[vk::binding(0, 0)]] Texture2D picture;
[[vk::binding(1, 0)]] SamplerState nearest;

struct Fade { float alpha; float3 pad; };
[[vk::push_constant]] ConstantBuffer<Fade> fade;

struct Out { float4 position : SV_Position; float2 uv : TEXCOORD; };

[shader("vertex")]
Out vertexMain(uint id : SV_VulkanVertexID) {
    Out o;
    float2 uv = float2(float((id << 1) & 2), float(id & 2));
    o.uv = uv;
    o.position = float4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0);
    return o;
}

[shader("fragment")]
float4 fragmentMain(Out i) : SV_Target {
    float4 c = picture.Sample(nearest, i.uv);
    return float4(c.rgb, c.a * fade.alpha);
}
