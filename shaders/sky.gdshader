shader_type sky;
uniform vec3 top : source_color = vec3(0.10, 0.22, 0.42);
uniform vec3 mid : source_color = vec3(0.36, 0.60, 0.68);
uniform vec3 low : source_color = vec3(0.96, 0.86, 0.68);
uniform vec3 planet : source_color = vec3(0.86, 0.72, 0.66);
uniform vec3 planet_dir = vec3(0.40, 0.50, -0.77);
uniform sampler2D noise : repeat_enable;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }

void sky() {
	vec3 d = EYEDIR;
	float h = clamp(d.y, 0.0, 1.0);
	vec3 c = mix(low, mid, smoothstep(0.0, 0.22, h));
	c = mix(c, top, smoothstep(0.18, 0.85, h));
	// stars stay visible by day
	vec2 g = d.xz / (abs(d.y) + 0.35) * 38.0;
	vec2 id = floor(g);
	float r = hash(id);
	float s = smoothstep(0.10 * r, 0.0, length(fract(g) - 0.5 - (vec2(hash(id + 3.0), hash(id + 7.0)) - 0.5) * 0.6));
	c += s * step(0.80, r) * smoothstep(0.25, 0.7, h) * 0.8;
	// flat cloud streaks
	if (d.y > 0.01) {
		float cl = texture(noise, d.xz / (d.y + 0.12) * vec2(0.05, 0.13)).r;
		c = mix(c, mix(low, vec3(1.0), 0.45), smoothstep(0.56, 0.58, cl) * smoothstep(0.02, 0.14, h) * (1.0 - smoothstep(0.25, 0.5, h)) * 0.7);
	}
	// the wormhole they came through: a slow green and violet whirl around a dead centre
	vec3 pd = normalize(planet_dir);
	vec3 px = normalize(cross(pd, vec3(0.25, 1.0, 0.1)));
	vec3 py = cross(px, pd);
	vec2 p = vec2(dot(d, px), dot(d, py)) / 0.24;
	if (dot(d, pd) > 0.0) {
		float r = length(p);
		float a = atan(p.y, p.x);
		float swirl = 0.5 + 0.5 * sin(a * 3.0 + log(r + 0.05) * 7.0 - TIME * 0.25);
		float arms = smoothstep(0.55, 0.9, swirl);
		float disk = smoothstep(2.3, 0.6, r);
		vec3 col = mix(vec3(0.30, 0.92, 0.70), vec3(0.62, 0.38, 0.98), 0.5 + 0.5 * sin(a + TIME * 0.05));
		float core = smoothstep(0.50, 0.42, r);
		float rim = smoothstep(0.08, 0.0, abs(r - 0.50));
		c = mix(c, col * 1.2, disk * (0.25 + arms * 0.55) * (1.0 - core));
		c = mix(c, vec3(0.85, 1.0, 0.95) * 1.7, rim);
		c = mix(c, vec3(0.015, 0.02, 0.04), core);
	}
	COLOR = c;
}
