// Glamarye Fast Effects — Clean D3D9 PS 3.0 Port for GameHub L4D2 Loader
//
// Based on Glamarye Fast Effects (v6.4.2) by Robert Jessop (rj200)
// Upstream: https://github.com/rj200/Glamarye_Fast_Effects_for_ReShade
// License:  MIT (see LICENSE)
//
// GameHub D3D9 Post-Processing Constant Register ABI:
//   s0 : Backbuffer color texture (linear filtered, clamp, non-sRGB)
//   c0 : (width, height, 1.0/width, 1.0/height)
//   c1 : (fxaa_strength, sharpen_strength, hdr_strength, vibrancy)
//   c2 : (fxaa_bias, max_sharp_diff, tone_map, edge_detect_sharpen)
//   c3 : (time_sec, frame_count, enabled, pass_index)

sampler2D sBackBuffer : register(s0);

float4 g_Resolution : register(c0);
float4 g_Params0    : register(c1);
float4 g_Params1    : register(c2);
float4 g_FrameInfo  : register(c3);

static const float3 LUMA_WEIGHTS = float3(0.2126, 0.7152, 0.0722);

// Fast sRGB <-> Linear approximation from Glamarye Fast Effects
float3 sRGBToLinearFast(float3 r)
{
    r = saturate(r);
    return max(r / 12.92, r * r);
}

float3 linearToSRGBFast(float3 r)
{
    r = max(r, 0.0);
    return min(r * 12.92, sqrt(r));
}

// Reinhard tone-map compensation from Glamarye Fast Effects
float3 undoTonemap(float3 c, float toneMap)
{
    c = saturate(c);
    float invTm = 1.0 / max(toneMap, 1.01);
    return c / max(1.0 - (1.0 - invTm) * c, 0.001);
}

float3 reapplyTonemap(float3 c, float toneMap)
{
    c = max(c, 0.0);
    float invTm = 1.0 / max(toneMap, 1.01);
    return c / ((1.0 - invTm) * c + 1.0);
}

float3 sampleLinear(float2 uv)
{
    return sRGBToLinearFast(tex2D(sBackBuffer, uv).rgb);
}

float4 PSMain(float2 uv : TEXCOORD0) : COLOR0
{
    const float2 pxSize = g_Resolution.zw;

    const float fxaaStrength      = saturate(g_Params0.x);
    const float sharpenStrength   = max(g_Params0.y, 0.0);
    const float hdrStrength       = saturate(g_Params0.z);
    const float vibrancy          = clamp(g_Params0.w, -0.5, 1.0);

    const float fxaaBias          = max(g_Params1.x, 0.001);
    const float maxSharpDiff      = clamp(g_Params1.y, 0.01, 0.30);
    const float toneMap           = max(g_Params1.z, 1.5);
    const float edgeDetectSharpen = saturate(g_Params1.w);

    // 1. Center sample + 4 bilinear diagonal taps (0.5px offset = 9-pixel 3x3 footprint)
    float3 origSrgb = tex2D(sBackBuffer, uv).rgb;
    float3 c  = sRGBToLinearFast(origSrgb);
    float3 ne = sampleLinear(uv + pxSize * float2( 0.5,  0.5));
    float3 sw = sampleLinear(uv + pxSize * float2(-0.5, -0.5));
    float3 se = sampleLinear(uv + pxSize * float2( 0.5, -0.5));
    float3 nw = sampleLinear(uv + pxSize * float2(-0.5,  0.5));

    float3 sum4 = (ne + nw) + (se + sw);

    // Glamarye smoothed 3x3 kernel: (1 2 1 / 2 0 2 / 1 2 1) / 12
    float3 smoothed = clamp((sum4 - c) * (1.0 / 3.0), c * 0.5, c * 2.0);
    smoothed = min(smoothed, 1.0);

    // 2. Glamarye Fast FXAA directional diamond step detector
    float dy = dot(LUMA_WEIGHTS, abs((ne + nw) - (se + sw)));
    float dx = dot(LUMA_WEIGHTS, abs((ne + se) - (nw + sw)));
    bool horiz = (dy > dx);

    float3 n2 = (horiz ? (ne + nw) : (ne + se)) - c;
    float3 s2 = (horiz ? (se + sw) : (nw + sw)) - c;

    const float edgeDist = 3.5;
    float2 wwOff = horiz ? float2(-edgeDist, 0.0) : float2(0.0,  edgeDist);
    float2 eeOff = horiz ? float2( edgeDist, 0.0) : float2(0.0, -edgeDist);

    float3 ww = sampleLinear(uv + pxSize * wwOff);
    float3 ee = sampleLinear(uv + pxSize * eeOff);

    float3 d1 = abs((ww - n2) - (ee - s2));
    float3 d2 = abs((ee - n2) - (ww - s2));

    float3 totalDiff = (d1 + d2) + 0.00004;
    float3 maxDiff   = max(d1, d2) + 0.00001 - fxaaBias * sqrt(max(smoothed, 0.0));
    float score      = dot(LUMA_WEIGHTS, maxDiff / totalDiff);
    float fxaaRatio  = saturate(2.0 * score - 1.0);

    // 3. Glamarye Intelligent Sharpening (median-weighted luma sharpen with smooth clamping)
    float3 sharpDiff = 0.0;
    if (sharpenStrength > 0.001)
    {
        float3 max4 = max(max(ne, nw), max(se, sw));
        float3 min4 = min(min(ne, nw), min(se, sw));
        float3 rawSharp = 2.0 * c + sum4 - 3.0 * (max4 + min4);

        // Sharpen along luminance to avoid chromatic haloing
        float lumaSharp = dot(LUMA_WEIGHTS, rawSharp);

        // Bound sharpening near black and white to prevent clipping artifacts
        float3 maxSharp = min(smoothed, 0.5 * c);
        maxSharp = min(maxSharp, 1.0 - max(smoothed, c));
        maxSharp = clamp(maxSharp, 0.00001, maxSharpDiff);

        float invStrength = 1.0 / sharpenStrength;
        sharpDiff = lumaSharp / (invStrength + abs(lumaSharp) / maxSharp);

        // Attenuate sharpening on detected stair-stepped edges so it works with FXAA
        sharpDiff *= (1.0 - fxaaRatio * edgeDetectSharpen);
    }

    // Apply FXAA first, then Intelligent Sharpening
    c = lerp(c, smoothed, fxaaRatio * fxaaStrength);
    c = saturate(c + sharpDiff);

    // 4. Subtle Fake HDR / Adaptive Local Contrast (Glamarye Reinhard compensation)
    if (hdrStrength > 0.001)
    {
        float3 cHdr = undoTonemap(c, toneMap);
        float3 areaAvg = undoTonemap(saturate(sum4 * 0.18 + (ww + ee) * 0.14), toneMap);

        float localRatio = dot(LUMA_WEIGHTS, max(cHdr - sharpDiff, 0.0)) /
                           max(dot(LUMA_WEIGHTS, areaAvg) * 2.0, 0.005);
        float contrast = (localRatio / (1.0 + localRatio)) + 0.6666667;
        contrast = lerp(1.0, contrast, hdrStrength * 0.85);

        // Subtle warm/cool indirect fill so dark shadows retain readable detail
        float3 boosted = cHdr * contrast;
        float3 cTone = reapplyTonemap(boosted, toneMap);
        c = lerp(c, saturate(cTone), hdrStrength);
    }

    // 5. Saturation-aware Color Vibrancy (boosts muted tones without clipping vivid colors)
    if (abs(vibrancy) > 0.001)
    {
        float luma = dot(LUMA_WEIGHTS, c);
        float maxC = max(c.r, max(c.g, c.b));
        float minC = min(c.r, min(c.g, c.b));
        float sat  = maxC - minC;
        float boost = 1.0 + vibrancy * (1.0 - saturate(sat));
        c = saturate(lerp(float3(luma, luma, luma), c, boost));
    }

    float3 outSrgb = saturate(linearToSRGBFast(c));
    return float4(lerp(origSrgb, outSrgb, saturate(g_FrameInfo.z)), 1.0);
}
