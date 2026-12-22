shader_type spatial;
// One unit cube, scaled per instance, becomes any building. Windows are sized in metres, so they
// always show the true scale. COLOR = wall colour. INSTANCE_CUSTOM: x type, y random, z lit share.
// types: 0 walls with windows, 1 plain, 2 glass tower, 3 corrugated shed, 4 glowing sign
varying vec3 lp;
varying flat vec3 sc;
varying flat vec3 nl;
varying flat vec4 cu;

void vertex() {
	sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	lp = (VERTEX + vec3(0.0, 0.5, 0.0)) * sc;
	nl = NORMAL;
	cu = INSTANCE_CUSTOM;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec3 c = COLOR.rgb;
	int type = int(cu.x + 0.5);
	bool side = abs(nl.y) < 0.5;
	EMISSION = vec3(0.0);
	if (side && type != 1) {
		float w = abs(nl.x) > 0.5 ? sc.z : sc.x;
		float u = (abs(nl.x) > 0.5 ? lp.z : lp.x) + w * 0.5;
		float v = lp.y;
		if (type == 3) {
			c *= mix(1.0, 0.80, step(0.5, fract(u * 0.9)));
			if (v < 5.0 && abs(fract(u / 13.0) - 0.5) < 0.17) c = vec3(0.10, 0.12, 0.16) + 0.05 * step(0.5, fract(v * 1.6));
		} else if (type == 4) {
			float bar = step(0.18, fract(v / sc.y * 3.0)) * step(0.06, fract(u / w)) * step(fract(u / w), 0.94);
			c = mix(vec3(0.05, 0.06, 0.09), COLOR.rgb, bar * step(0.25, hash(floor(vec2(u * 0.7, v / sc.y * 3.0)) + cu.y)));
			EMISSION = c * 0.9;
		} else {
			float bays = max(1.0, floor(w / (type == 2 ? 2.4 : 3.3)));
			float bu = u / w * bays;
			float fl = 3.4;
			float fv = v / fl;
			vec2 id = vec2(floor(bu), floor(fv));
			vec2 q = vec2(fract(bu), fract(fv));
			float h = hash(id + cu.y * 91.0 + nl.xz * 7.0);
			bool top = v > sc.y - 1.2;
			bool ground = v < fl * 1.25 && cu.y > 0.25;
			vec3 glass = mix(vec3(0.075, 0.13, 0.19), vec3(0.26, 0.45, 0.55), step(0.62, h) * 0.7 + 0.22 * step(q.x + q.y, 1.0));
			glass = mix(glass, vec3(0.02, 0.022, 0.03), step(h, 0.38));   // blown out
			float in_w;
			if (type == 2) in_w = step(0.07, q.x) * step(0.10, q.y);
			else in_w = step(0.20, q.x) * step(q.x, 0.80) * step(0.24, q.y) * step(q.y, 0.82);
			if (ground) {
				in_w = step(0.07, q.x) * step(q.x, 0.93) * step(0.4, v) * step(v, 3.0);
				if (v > 3.1 && v < 3.9) c = mix(c, vec3(0.75, 0.22, 0.12), step(0.5, hash(vec2(floor(bu / 2.0), cu.y))));
			} else if (type == 0 && q.y < 0.10) c *= 0.80;
			if (!top) {
				c = mix(c, glass, in_w);
				float on = in_w * step(1.0 - cu.z, hash(id * 1.7 + cu.y * 13.0));
				EMISSION = vec3(0.95, 0.70, 0.36) * on * 0.45;
				// soot from the bottom up, and rust streaks down from the windows
				c *= mix(0.62, 1.0, smoothstep(0.0, 9.0, v));
				c *= 1.0 - 0.16 * step(0.82, hash(vec2(floor(bu * 2.0), cu.y))) * smoothstep(0.0, 1.0, fract(-fv));
			} else c *= 0.88;
		}
	} else if (!side) {
		vec2 e = min(lp.xz + sc.xz * 0.5, sc.xz * 0.5 - lp.xz);
		if (type != 1) c = mix(c * 0.62, c, step(min(e.x, e.y), 0.7));
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
}

void light() {
	float d = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.02, 0.07, d) * smoothstep(0.35, 0.55, ATTENUATION);
	DIFFUSE_LIGHT += lit * 0.72 * LIGHT_COLOR / PI;
}
