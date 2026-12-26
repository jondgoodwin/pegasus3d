// W669: the few directions of a written sky that light a world, read from Cone's sky-view table as the sky is drawn (skyair.cone), per
// unit of the sun's illuminance above the air and with no night floor: [0] the cosine-weighted average of the upper hemisphere (the sky's
// irradiance on flat ground over pi), [1] the zenith, [2] the horizon away from the sun, [3] the horizon toward it. Compiled by
// tools/shaders/shaders.py and embedded in skyair.cone.

import atmosphere;

[[vk::binding(0, 0)]] ConstantBuffer<AtmosphereParams> params;
[[vk::binding(1, 0)]] Texture2D<float4> skyView;
[[vk::binding(2, 0)]] SamplerState skySampler;
[[vk::binding(3, 0)]] RWStructuredBuffer<float4> samples;

// The golden angle, radians: the turn between one direction of the average and the next
static const float GOLDEN_ANGLE = 2.39996323;
static const int DIRECTIONS = 256;

[shader("compute")]
[numthreads(1, 1, 1)]
void main(uint3 id : SV_DispatchThreadID) {
    // Directions spread with a density of the cosine to the zenith (a Fibonacci spiral on the disc under the hemisphere)
    float3 sum = float3(0.0, 0.0, 0.0);
    for (int i = 0; i < DIRECTIONS; i++) {
        float u = (float(i) + 0.5) / float(DIRECTIONS);
        float phi = float(i) * GOLDEN_ANGLE;
        float r = sqrt(u);
        float3 dir = float3(r * cos(phi), sqrt(1.0 - u), r * sin(phi));
        sum += atmosphereSkyRadiance(params, skyView, skySampler, dir);
    }
    float3 flat = float3(params.sun.x, 0.0, params.sun.z);
    float3 toward = length(flat) > 0.001 ? normalize(flat) : float3(1.0, 0.0, 0.0);
    float3 low = float3(0.0, 0.05, 0.0);
    samples[0] = float4(sum / float(DIRECTIONS), 0.0);
    samples[1] = float4(atmosphereSkyRadiance(params, skyView, skySampler, float3(0.0, 1.0, 0.0)), 0.0);
    samples[2] = float4(atmosphereSkyRadiance(params, skyView, skySampler, normalize(low - toward)), 0.0);
    samples[3] = float4(atmosphereSkyRadiance(params, skyView, skySampler, normalize(toward + low)), 0.0);
}
