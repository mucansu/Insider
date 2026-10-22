// Vision fog, lite variant (IS-075; `--low-gfx` / FogLayer.set_lite): same data texture, transition and tone tokens as
// fog_layer.gdshader, but NO screen read (no back-buffer copy; Intel UHD cost risk, Godot issue 108935) and
// therefore no colour drain. The fog is an alpha-blended overlay: unknown is still an opaque flat tone (alpha 1),
// memory/ambient darken the content underneath with the same alphas. Rule identical, look different (colour drain only in full).
shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform sampler2D prev_data : filter_linear, repeat_disable;
uniform sampler2D next_data : filter_linear, repeat_disable;
uniform float blend_t = 1.0;
uniform vec2 grid_size = vec2(1.0);
uniform float tile_px = 32.0;
uniform float edge_px = 8.0;
uniform vec4 unknown_color;
uniform vec4 memory_color;
uniform vec4 peripheral_color;
uniform vec4 hatch_color;
uniform vec2 view_origin;
uniform float view_radius = 0.0;
uniform float soft_edge_px = 0.0;
uniform float hatch_step_px = 8.0;
uniform float hatch_width_px = 1.5;

void fragment() {
	vec2 grid_pos = UV * grid_size;
	vec2 world = grid_pos * tile_px;
	vec2 t = grid_pos - 0.5;
	vec2 cell = floor(t);
	vec2 f = clamp((fract(t) - 0.5) * (tile_px / max(edge_px, 0.001)) + 0.5, 0.0, 1.0);
	vec2 uv = (cell + f + 0.5) / grid_size;
	vec4 d = mix(texture(prev_data, uv), texture(next_data, uv), blend_t);
	float seen = clamp(1.0 - d.r - d.g - d.b, 0.0, 1.0);
	float fade = 0.0;
	if (soft_edge_px > 0.0) {
		fade = smoothstep(view_radius - soft_edge_px, view_radius, distance(world, view_origin));
	}
	float wu = d.r;
	float wm = d.g + seen * fade;
	float wp = d.b;
	float a = clamp(wu * unknown_color.a + wm * memory_color.a + wp * peripheral_color.a, 0.0, 1.0);
	vec3 tint = (wu * unknown_color.a * unknown_color.rgb + wm * memory_color.a * memory_color.rgb
			+ wp * peripheral_color.a * peripheral_color.rgb) / max(a, 0.0001);
	// Dark-zone hatch on top of the tint: result = mix(mix(under, tint, a), hatch, h) expressed as one blend_mix output.
	float h = 0.0;
	if (d.a > 0.01) {
		float s = mod(world.x + world.y, hatch_step_px);
		h = hatch_color.a * d.a * step(s, hatch_width_px);
	}
	float out_a = 1.0 - (1.0 - a) * (1.0 - h);
	vec3 rgb = (tint * a * (1.0 - h) + hatch_color.rgb * h) / max(out_a, 0.0001);
	COLOR = vec4(rgb, out_a);
}
