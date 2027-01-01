// W565 (Sky 1): Pegasus's sky for a fixed hour: one full-screen draw at the far plane. The sky's colour is Cone's physical atmosphere
// (W669, render's atmosphere.slang: its sky-view table, with the night's floor added) and over it the analyticdaylight package's stars,
// the sun's disc and the moon's with its phase: no clouds, wind, weather fields or horizon haze. A custom pipeline (render's custom.cone)
// made by skyfx.cone and drawn through Pegasus's draw list; the mesh it is given is mesh's plane (-1 to 1 in x and z), whose x and z are
// the screen's. Group 0 is render's frame; group 1 the material's: its parameters (288 bytes: the package's DaySkyParams from skyrec.cone's
// `packSky`, then the atmosphere's AtmosphereParams and the clouds' two vectors, skydraw.cone; W754: under clouds the atmosphere's
// colour is grayed and dimmed as the cover closes, and the discs and stars keep `CloudDim.seen`), the sky-view table and render's sampler. Compiled by
// tools/shaders/shaders.py and embedded in skyfx.cone.
//
// Where no geometry is below the horizon (past the sea's end, 4 km: the far plane is a fraction of the way to the true horizon when the eye
// is high) the sky there is a flat grey, so the colour the distant sea has there is carried on, as the old browser's does: its body and
// the sky it mirrors at that glancing angle (water.slang's). It reads the frame's ambient and sun, which render's Sky sets.

import renderframe;
import analyticdaylight;
import atmosphere;

struct Params {
    DaySkyParams sky;
    AtmosphereParams air;
    float4 clouds;     // x the share of stars and discs kept, y the gray, z the brightness
    float4 grayTint;
};

[[vk::binding(0, 1)]] ConstantBuffer<Params> params;
[[vk::binding(1, 1)]] Texture2D<float4> skyView;
[[vk::binding(2, 1)]] SamplerState skySampler;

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

[shader("fragment")]
float4 fragmentMain(VertexOutput input) : SV_Target {
    // The direction this pixel looks in (the pixel's ray through the far plane's point; where an oblique near plane tilts the far
    // "plane" so a ray never meets it in front of the eye, the point where the ray crosses depth 0 is used: skyshader.slang's note)
    float4 farPoint = mul(frame.inverseViewProjection, float4(input.ndc, 1.0, 1.0));
    float4 nearPoint = mul(frame.inverseViewProjection, float4(input.ndc, 0.0, 1.0));
    float3 farDir = farPoint.xyz / farPoint.w - frame.cameraPosition.xyz;
    float3 nearDir = nearPoint.xyz / nearPoint.w - frame.cameraPosition.xyz;
    float3 dir = normalize(farPoint.w > 0.0 ? farDir : nearDir);
    float pixel = length(fwidth(dir));
    DaySkyParams sky = params.sky;
    float3 color = atmosphereSkyRadiance(params.air, skyView, skySampler, dir) + sky.nightSky.rgb;
    // The clouds overhead: toward the gray of its luminance, then dimmed (skylight.cone's CloudDim.skyColor)
    float luma = dot(color, float3(0.2126, 0.7152, 0.0722));
    color = lerp(color, luma * params.grayTint.rgb, params.clouds.y) * params.clouds.z;
    float kept = params.clouds.x;
    // The stars and the moon are set to read the same however the exposure is: the brightest star at 0.9 of the display's white and the
    // moon's disc at 2.5 (so its seas show), unless the physical radiance is less (the moon at 2500 nits is far brighter than any night's
    // exposure shows detail in). The stars' time is fixed (0): a sky for one hour has no clock, so they do not twinkle
    float exposure = max(frame.exposure.x, 1e-9);
    color += starRadiance(dir, sky, pixel, 0.0, 0.9 / exposure) * kept;
    color += sunDiscRadiance(dir, sky) * kept;
    color += moonDiscRadiance(dir, sky) * min(1.0, 2.5 / (max(sky.moonDisc.g, 1.0) * exposure)) * kept;
    // Below the horizon, where no geometry is: the colour of the distant sea
    float cosV = saturate(0.0 - dir.y);
    float seaF = 0.02 + 0.98 * pow(1.0 - cosV, 5.0);
    float3 seaLight = frame.ambient.rgb + frame.lightColor.rgb * (max(frame.lightDirection.y, 0.0) / 3.14159265);
    float3 seaFar = float3(0.0055, 0.050, 0.075) * seaLight * (1.0 - seaF) + frame.ambient.rgb * 2.0 * seaF;
    color = lerp(color, seaFar, smoothstep(0.0, -0.004, dir.y));
    return float4(min(color * frame.exposure.x, 200.0), 1.0);
}
