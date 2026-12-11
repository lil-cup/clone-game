shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled;

uniform sampler2D atlas : filter_linear, repeat_disable;
varying flat float tile;

void vertex() {
	tile = round(INSTANCE_CUSTOM.r * 100.0);
	vec3 origin = MODELVIEW_MATRIX[3].xyz;
	vec2 size = vec2(length(MODELVIEW_MATRIX[0].xyz), length(MODELVIEW_MATRIX[1].xyz));
	POSITION = PROJECTION_MATRIX * vec4(origin + vec3(VERTEX.xy * size, 0.0), 1.0);
}

void fragment() {
	vec2 cell = vec2(mod(tile, 11.0), floor(tile / 11.0));
	vec2 uv = (cell + UV) / vec2(11.0, 10.0);
	vec2 mask = texture(atlas, uv).rg;
	ALBEDO = mix(COLOR.rgb, vec3(1.0), clamp(mask.r / max(mask.g, 0.001), 0.0, 1.0));
	ALPHA = mask.g * COLOR.a;
}
