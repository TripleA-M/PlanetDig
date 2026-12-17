shader_type canvas_item;
// Dig-compatible heat haze for WeatherFX free pack gap.
// Screen-space vertical shimmer; drop-in so WeatherFX.add(..., "heat_haze") works.
// Not the paid Weather FX binary — procedural digger-style stand-in.

#include "weather_common.gdshaderinc"

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform float density : hint_range(0.0, 1.0) = 0.55;
uniform float wind : hint_range(-1.0, 1.0) = 0.15;
uniform float distortion : hint_range(0.0, 8.0) = 2.4; // pixels of warp at full strength
uniform float band_top : hint_range(0.0, 1.0) = 0.15; // haze stronger toward ground
uniform float warm_tint : hint_range(0.0, 1.0) = 0.18;
uniform vec4 color : source_color = vec4(1.0, 0.85, 0.55, 1.0);

void fragment() {
	vec2 uv = wfx_uv(UV);
	vec2 local = uv * rect_size;
	float time = TIME * speed;
	float ground = smoothstep(band_top, 1.0, uv.y);
	float strength = density * ground * intensity;

	vec2 p = (local + world_origin) * 0.035;
	p.x += time * wind * 0.35 + seed;
	float n1 = wfx_fbm(p + vec2(time * 0.08, 0.0));
	float n2 = wfx_fbm(p * 1.7 + vec2(4.1, time * 0.11));
	vec2 offset = vec2(
		(n1 - 0.5) * 2.0,
		(n2 - 0.5) * 1.2
	) * (distortion / max(rect_size.y, 1.0)) * strength;

	vec2 sample_uv = clamp(SCREEN_UV + offset, vec2(0.001), vec2(0.999));
	vec3 scene = texture(screen_texture, sample_uv).rgb;
	vec3 tinted = mix(scene, scene * color.rgb, warm_tint * strength);
	// Slight shimmer alpha so stack with fog still reads; mostly warp.
	float a = clamp(0.35 + 0.55 * strength, 0.0, 1.0);
	COLOR = wfx_finish(vec4(tinted, a), uv);
}
