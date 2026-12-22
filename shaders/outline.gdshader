shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;
uniform vec3 ink : source_color = vec3(0.05, 0.06, 0.10);
uniform float width = 0.045;

void vertex() {
	vec3 n = normalize(COLOR.rgb * 2.0 - 1.0);
	float dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	VERTEX += n * width * clamp(dist / 26.0, 0.35, 2.6);
}

void fragment() { ALBEDO = ink; }
