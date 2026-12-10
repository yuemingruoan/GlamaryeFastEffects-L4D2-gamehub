/// <reference path="../../../mod-sdk/Mod-SDK/types/mod.d.ts" />

function parseOptionFloat(raw, fallback) {
  const n = Number(raw);
  return Number.isFinite(n) ? n : fallback;
}

export async function prepare(ctx) {
  const opts = ctx.self.options || {};
  const fxaaEnabled = opts.fxaa_enabled !== false;
  const sharpness = parseOptionFloat(opts.sharpness, 0.75);
  const hdrStrength = parseOptionFloat(opts.hdr_strength, 0.25);
  const vibrancy = parseOptionFloat(opts.vibrancy, 0.15);

  await sdk.loader.call("gamehub.shader", {
    shaders_dir: "shaders",
    techniques: ["GlamaryeFastEffects"],
    uniforms: {
      fxaa_strength: fxaaEnabled ? 1.0 : 0.0,
      sharpen_strength: sharpness,
      hdr_strength: hdrStrength,
      vibrancy: vibrancy,
      fxaa_bias: 0.02,
      max_sharp_diff: 0.10,
      tone_map: 3.0,
      edge_detect_sharpen: 1.0,
    },
  });

  sdk.log.info(
    `Glamarye Fast Effects registered (fxaa=${fxaaEnabled}, sharpness=${sharpness}, hdr=${hdrStrength}, vibrancy=${vibrancy})`,
  );
}
