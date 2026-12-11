shader_type spatial;
render_mode cull_disabled;

uniform vec3 stripe_color : source_color;
uniform float center;
uniform float corner_radius;
uniform float straight_length;
uniform float side_length;
uniform float spacing;
uniform float scroll_offset;

void vertex() {
	float distance = mod(scroll_offset + float(INSTANCE_ID) * spacing, 4.0 * side_length);
	int side = int(distance / side_length);
	float along = distance - float(side) * side_length;
	float angle = max(0.0, along - straight_length) / corner_radius;
	vec2 forward = vec2(cos(angle), -sin(angle));
	vec2 point = vec2(-center + corner_radius + along, center);
	if (along >= straight_length) {
		point = vec2(center - corner_radius) + corner_radius * vec2(sin(angle), cos(angle));
	}
	point += forward * VERTEX.x + vec2(-forward.y, forward.x) * VERTEX.z;
	if (side == 1) {
		point = vec2(point.y, -point.x);
	} else if (side == 2) {
		point = -point;
	} else if (side == 3) {
		point = vec2(-point.y, point.x);
	}
	VERTEX = vec3(point.x, VERTEX.y, point.y);
}

void fragment() {
	ALBEDO = stripe_color;
}
