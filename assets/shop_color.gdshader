shader_type canvas_item;

uniform bool locked = false;

void fragment() {
	vec4 icon = COLOR;
	float lightness = dot(icon.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 saturated = mix(vec3(lightness), icon.rgb, 1.15);
	vec3 rgb = locked ? vec3(lightness * 0.72) : clamp(saturated * 1.08, 0.0, 1.0);
	COLOR = vec4(rgb, icon.a);
}
