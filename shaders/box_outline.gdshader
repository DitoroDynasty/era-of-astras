shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;
void vertex() {
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	float dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	VERTEX += sign(VERTEX) * 0.05 * clamp(dist / 26.0, 0.35, 3.2) / sc;
}
void fragment() { ALBEDO = vec3(0.035, 0.042, 0.07); }
