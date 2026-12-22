shader_type spatial;
// COLOR: flat-ground colour. UV + UV2.x: cliff colour. Both linear, blended between biomes per vertex.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
varying vec3 wpos;
varying vec3 wn;
varying vec3 cliff_a;
varying vec3 flat_a;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cliff_a = vec3(UV, UV2.x);
	flat_a = COLOR.rgb;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float n = texture(noise, wpos.xz * 0.006).r;
	float n2 = texture(noise, wpos.xz * 0.045 + 0.3).r;
	vec3 fl = mix(flat_a, flat_a * vec3(0.84, 0.80, 0.76), smoothstep(0.50, 0.53, n * 0.7 + n2 * 0.3));
	fl *= mix(1.0, 0.93, smoothstep(0.60, 0.62, n2));
	float band = fract(wpos.y * 0.16 + n * 0.8);
	vec3 cl = mix(cliff_a, cliff_a * vec3(0.66, 0.60, 0.62), step(0.62, band));
	ALBEDO = mix(cl, fl, smoothstep(0.80, 0.84, wn.y + (n2 - 0.5) * 0.12));
	ROUGHNESS = 1.0;
}

void light() {
	float d = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.05, 0.12, d) * smoothstep(0.3, 0.6, ATTENUATION);
	DIFFUSE_LIGHT += lit * 0.80 * LIGHT_COLOR / PI;
}
