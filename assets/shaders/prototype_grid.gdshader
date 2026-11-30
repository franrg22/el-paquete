// Material de prototipo: cuadrícula en espacio mundo (1 m) con proyección triplanar.
// Sirve para medir distancias y alturas a ojo mientras no hay arte final.
shader_type spatial;

uniform vec3 base_color : source_color = vec3(0.55);
uniform vec3 line_color : source_color = vec3(0.25);
uniform float grid_size = 1.0;
uniform float line_width = 0.025;
uniform float sub_grid_strength = 0.3;
uniform float checker_strength = 0.06;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.85;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float grid_lines(vec2 p, float size, float width) {
	vec2 d = abs(fract(p / size - 0.5) - 0.5) * size;
	vec2 fw = max(fwidth(p), vec2(1e-4));
	vec2 l = 1.0 - smoothstep(vec2(width) - fw, vec2(width) + fw, d);
	return max(l.x, l.y);
}

void fragment() {
	vec3 n = abs(world_normal);
	vec2 p;
	if (n.y >= n.x && n.y >= n.z) {
		p = world_pos.xz;
	} else if (n.x >= n.z) {
		p = world_pos.zy;
	} else {
		p = world_pos.xy;
	}
	float major = grid_lines(p, grid_size, line_width);
	float minor = grid_lines(p, grid_size * 0.25, line_width * 0.5) * sub_grid_strength;
	vec2 cell = floor(p / grid_size);
	float checker = mod(cell.x + cell.y, 2.0);
	vec3 col = base_color * mix(1.0 - checker_strength, 1.0, checker);
	col = mix(col, line_color, max(major, minor));
	ALBEDO = col;
	ROUGHNESS = roughness_value;
}
