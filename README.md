# Glamarye Fast Effects for Left 4 Dead 2 (`com.gamehub.l4d2.glamarye_shaders`)

Clean single-pass **Direct3D 9 Pixel Shader 3.0 (`ps_3_0`)** port of **Glamarye Fast Effects** for the GameHub L4D2 Mod Loader (`com.gamehub.l4d2.loader`), requiring **zero ReShade binaries**.

## Upstream Attribution

Based on **[Glamarye Fast Effects](https://github.com/rj200/Glamarye_Fast_Effects_for_ReShade)** by **Robert Jessop (`rj200`)** (with blur design inspiration from Alex Tuderan), licensed under the **MIT License** (see [LICENSE](LICENSE)).

## Ported Post-Processing Pipeline (Single-Pass D3D9 `ps_3_0`)

1. **Fast Linear Color Space**: Fast gamma 2.0 sRGB <-> Linear conversion (`max(r / 12.92, r * r)` and `min(r * 12.92, sqrt(r))`).
2. **Glamarye Fast FXAA**: 7-tap bilinear diagonal + directional step detector (`±0.5px` diagonals + `±3.5px` along edge axis) that smooths stair-stepped edges while preserving HUD text and crisp details.
3. **Glamarye Intelligent Sharpening**: Median-weighted luma sharpen (`2*c + sum4 - 3*(max4 + min4)`) with Reinhard-style smooth clamping and automatic edge attenuation `(1 - fxaa_ratio)` so sharpening never reintroduces jaggies.
4. **Adaptive Contrast / Fake HDR**: Glamarye's Reinhard tone-map expansion (`undoTonemap` -> local contrast lift -> `reapplyTonemap`) paired with selective saturation-aware **Color Vibrancy**.

## Live Toggle & Options

- Press **`F10`** in-game to toggle post-processing on/off live.
- Configure **Fast FXAA**, **Intelligent Sharpening**, **Fake HDR / Adaptive Contrast**, and **Color Vibrancy** directly in the GameHub Mod Manager UI.

## Shader Compilation

Precompiled to DXBC PS 3.0 (`shaders/glamarye_fast_effects.cso`) using Windows SDK `fxc.exe`:

```bat
fxc.exe /T ps_3_0 /E PSMain /O3 /Fo shaders\glamarye_fast_effects.cso shaders\glamarye_fast_effects.hlsl
```
