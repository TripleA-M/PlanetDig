shader_type canvas_item;
## PLACEHOLDER menu backdrop: screen mip blur + darken (no custom art).
## Used by DigMenuChrome behind pause / modal overlays.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float blur_lod : hint_range(0.0, 4.0) = 2.0;
uniform float dim : hint_range(0.0, 1.0) = 0.55;

void fragment() {
	vec3 col = textureLod(screen_texture, SCREEN_UV, blur_lod).rgb;
	col *= (1.0 - dim);
	COLOR = vec4(col, 1.0);
}
