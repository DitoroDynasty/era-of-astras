shader_type spatial;
// Two-tone cel shading. UV.x selects a palette slot, COLOR carries the smooth normal used by the outline pass.
uniform vec3 pal[7] : source_color;
uniform float hurt = 0.0;      // 0..1 grime on damaged parts
uniform float flash = 0.0;     // white hit flash
uniform float glow_power = 1.6;
varying flat int slot;
varying vec3 opos;

void vertex() {
	slot = int(UV.x + 0.5);
	opos = VERTEX;
}

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }

void fragment() {
	vec3 c = pal[slot];
	float n = hash(floor(opos * 3.0));
	c = mix(c, c * 0.30, step(1.0 - hurt * 0.55, n));
	ALBEDO = mix(c, vec3(1.0), flash * 0.7);
	ROUGHNESS = 1.0;
	EMISSION = (slot == 3) ? pal[3] * glow_power * (1.0 - hurt * 0.5) : vec3(flash * 0.4);
	if (slot == 6) {
		METALLIC = 0.0;
		EMISSION += pal[6] * 0.08;   // alien metal has a faint sheen of its own
	}
}

void light() {
	float d = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.02, 0.07, d) * smoothstep(0.35, 0.55, ATTENUATION);
	float high = smoothstep(0.80, 0.83, d) * lit * 0.22;
	DIFFUSE_LIGHT += (lit * 0.70 + high * 0.8) * LIGHT_COLOR / PI;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	SPECULAR_LIGHT += step(0.45, rim) * lit * 0.14 * LIGHT_COLOR / PI;
}
