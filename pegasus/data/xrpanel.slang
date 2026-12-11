// The headset panels' compose pass (W428, src/xrpanel.cone): a kit texture on a flat quad in the world, drawn after the world with NO depth
// test, so a part of the world can never cover a panel. The push constant is the four columns of model-view-projection (the unit quad
// scaled to the panel's size in metres is already in it) and the panel's alpha. Rebuild:
//   slangc data/xrpanel.slang -target spirv -fvk-use-entrypoint-name -o data/xrpanel.spv
[[vk::binding(0, 0)]] Texture2D picture;
[[vk::binding(1, 0)]] SamplerState linearSampler;

struct Push { float4 c0; float4 c1; float4 c2; float4 c3; float alpha; float3 pad; };
[[vk::push_constant]] ConstantBuffer<Push> push;

struct Out { float4 position : SV_Position; float2 uv : TEXCOORD; };

[shader("vertex")]
Out vertexMain(uint id : SV_VulkanVertexID) {
    // two triangles of the unit quad: corners 0 1 2, 2 1 3 (x right, y down in the picture)
    uint corner = (id < 3) ? id : (id == 3 ? 2 : (id == 4 ? 1 : 3));
    float2 uv = float2(float(corner & 1), float(corner >> 1));
    float4 local = float4(uv.x - 0.5, 0.5 - uv.y, 0.0, 1.0);
    Out o;
    o.uv = uv;
    o.position = push.c0 * local.x + push.c1 * local.y + push.c2 * local.z + push.c3 * local.w;
    return o;
}

[shader("fragment")]
float4 fragmentMain(Out i) : SV_Target {
    float4 c = picture.Sample(linearSampler, i.uv);
    return float4(c.rgb * push.alpha, c.a * push.alpha);   // premultiplied, as the kit's surfaces are
}
