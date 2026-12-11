shader_type spatial;

uniform vec3 span;
uniform float rise;
uniform float radius;
uniform vec3 first_color : source_color;
uniform vec3 second_color : source_color;

void vertex() {
	float t = VERTEX.y;
	vec3 side = cross(span, vec3(0.0, 1.0, 0.0));
	if (dot(side, side) < 0.000001) {
		side = vec3(1.0, 0.0, 0.0);
	}
	side = normalize(side);
	vec3 direction = span + vec3(0.0, (1.0 - 2.0 * t) * 2.0 * rise, 0.0);
	vec3 tangent = normalize(dot(direction, direction) > 0.000001 ? direction : span);
	vec3 radial = side * VERTEX.x + cross(tangent, side) * VERTEX.z;
	VERTEX = span * (t - 0.5) + vec3(0.0, 2.0 * rise * t * (1.0 - t), 0.0) + radial * radius;
	NORMAL = radial;
}

void fragment() {
	ALBEDO = mix(first_color, second_color, UV.x);
	ROUGHNESS = 0.25;
	SPECULAR = 0.4;
}
