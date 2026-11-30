// Barra de stamina flotante sobre la cabeza del repartidor (billboard).
// Usa parámetros de instancia: todos los jugadores comparten material.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled, fog_disabled;

instance uniform float fill : hint_range(0.0, 1.0) = 1.0;
instance uniform float opacity : hint_range(0.0, 1.0) = 1.0;
instance uniform float exhausted : hint_range(0.0, 1.0) = 0.0;

uniform vec4 fill_color : source_color = vec4(1.0, 0.78, 0.1, 1.0);
uniform vec4 exhausted_color : source_color = vec4(0.95, 0.25, 0.15, 1.0);
uniform vec4 back_color : source_color = vec4(0.05, 0.05, 0.08, 0.75);
uniform float border = 0.12;

void vertex() {
	// Billboard que conserva la escala del nodo.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
		INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz),
		INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz),
		MODEL_MATRIX[3]);
}

void fragment() {
	// Margen interior proporcional al alto de la barra.
	vec2 uv = UV;
	float aspect = 8.0;
	vec2 inner = vec2(border / aspect, border);
	bool inside = uv.x > inner.x && uv.x < 1.0 - inner.x && uv.y > inner.y && uv.y < 1.0 - inner.y;
	float t = (uv.x - inner.x) / (1.0 - 2.0 * inner.x);
	vec4 bar_col = mix(fill_color, exhausted_color, exhausted);
	vec4 col = back_color;
	if (inside && t <= fill) {
		col = bar_col;
	}
	ALBEDO = col.rgb;
	ALPHA = col.a * opacity;
}
