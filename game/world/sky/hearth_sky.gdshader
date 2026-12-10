shader_type sky;
// Hazelett sky: day, dusk and night in one shader (see docs/milestones/A7-sky-and-bitten-moon.md).
// The driver (sky_driver.gd) blends night/dusk and moves the sun and the Bitten Moon.

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform float dusk : hint_range(0.0, 1.0) = 1.0;
uniform vec3 sun_dir = vec3(-0.48, 0.03, -0.88);
uniform vec3 moon_dir = vec3(0.55, 0.42, -0.72);
uniform float spin = 0.0;
uniform float aurora = 0.55;
uniform float clock = 0.0;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453123);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash13(i);
	float n100 = hash13(i + vec3(1, 0, 0));
	float n010 = hash13(i + vec3(0, 1, 0));
	float n110 = hash13(i + vec3(1, 1, 0));
	float n001 = hash13(i + vec3(0, 0, 1));
	float n101 = hash13(i + vec3(1, 0, 1));
	float n011 = hash13(i + vec3(0, 1, 1));
	float n111 = hash13(i + vec3(1, 1, 1));
	return mix(mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
			mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise3(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

vec3 rotate_y(vec3 d, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(c * d.x + s * d.z, d.y, -s * d.x + c * d.z);
}

// One layer of stars: a random point per 3D cell around the sky sphere.
vec3 stars(vec3 d, float scale, float density, float size) {
	vec3 p = d * scale;
	vec3 cell = floor(p);
	vec3 r = hash33(cell);
	if (r.x > density) {
		return vec3(0.0);
	}
	vec3 star = cell + 0.2 + 0.6 * hash33(cell + 7.0);
	float dist = length(p - star);
	float twinkle = 0.65 + 0.35 * sin(clock * (1.3 + 3.0 * r.y) + r.z * 40.0);
	float core = smoothstep(size, 0.0, dist) * twinkle;
	vec3 tint = mix(vec3(1.0, 0.86, 0.66), vec3(0.70, 0.82, 1.0), r.y);
	tint = mix(tint, vec3(1.0, 0.68, 0.86), step(0.82, r.z));
	return tint * core * (1.4 + 2.0 * r.z);
}

void basis_for(vec3 n, out vec3 t, out vec3 b) {
	t = normalize(cross(abs(n.y) > 0.95 ? vec3(1, 0, 0) : vec3(0, 1, 0), n));
	b = cross(n, t);
}

// The Bitten Moon: a cratered disc with a big chomp taken out of its upper right,
// tooth-mark scallops along the bite edge. Returns rgb in .rgb, coverage in .a.
vec4 bitten_moon(vec3 d, vec3 m) {
	vec3 t;
	vec3 b;
	basis_for(m, t, b);
	float facing = dot(d, m);
	if (facing < 0.85) {
		return vec4(0.0);
	}
	vec2 uv = vec2(dot(d, t), dot(d, b)) / 0.11;
	float r = length(uv);
	float disc = 1.0 - smoothstep(0.97, 1.0, r);
	vec2 bite = vec2(0.80, 0.52);
	float bite_r = 0.58;
	float ang = atan(uv.y - bite.y, uv.x - bite.x);
	float teeth = 0.06 * abs(sin(ang * 9.0));
	float bitten = smoothstep(bite_r + teeth - 0.03, bite_r + teeth, length(uv - bite));
	float cover = disc * bitten;
	float craters = 0.0;
	craters += smoothstep(0.24, 0.16, length(uv - vec2(-0.35, -0.2)));
	craters += smoothstep(0.17, 0.10, length(uv - vec2(0.1, -0.52)));
	craters += smoothstep(0.13, 0.07, length(uv - vec2(-0.48, 0.42)));
	craters += smoothstep(0.10, 0.05, length(uv - vec2(0.25, 0.05)));
	float mottling = fbm(vec3(uv * 3.0, 4.0));
	vec3 col = mix(vec3(0.93, 0.92, 0.98), vec3(0.70, 0.71, 0.84), clamp(craters * 0.55 + mottling * 0.35, 0.0, 1.0));
	col *= 0.86 + 0.14 * (1.0 - r);
	return vec4(col, cover);
}

// Ringed planet, low over the treeline. Faint by day, clear at night.
vec4 ringed_planet(vec3 d) {
	vec3 p = normalize(vec3(0.9, 0.27, 0.42));
	vec3 t;
	vec3 b;
	basis_for(p, t, b);
	if (dot(d, p) < 0.95) {
		return vec4(0.0);
	}
	vec2 uv = vec2(dot(d, t), dot(d, b)) / 0.05;
	float tilt = 0.35;
	vec2 ruv = vec2(uv.x * cos(tilt) + uv.y * sin(tilt), -uv.x * sin(tilt) + uv.y * cos(tilt));
	float body = 1.0 - smoothstep(0.96, 1.0, length(uv));
	float bands = 0.5 + 0.5 * sin(ruv.y * 9.0 + fbm(vec3(ruv * 2.0, 1.0)) * 2.0);
	vec3 planet = mix(vec3(0.86, 0.62, 0.48), vec3(0.62, 0.46, 0.58), bands);
	planet *= 0.55 + 0.45 * smoothstep(-1.0, 0.8, ruv.x + ruv.y * 0.3);
	vec2 ring_uv = vec2(ruv.x, ruv.y * 4.2);
	float rr = length(ring_uv);
	float ring = smoothstep(1.35, 1.42, rr) * (1.0 - smoothstep(2.05, 2.15, rr));
	ring *= 0.55 + 0.45 * sin(rr * 30.0);
	float behind = step(0.0, ruv.y) * body;
	ring *= 1.0 - behind;
	vec3 col = mix(planet * body, vec3(0.86, 0.78, 0.70), ring);
	return vec4(col, max(body, ring * 0.9));
}

vec3 shooting_star(vec3 d) {
	float period = 7.0;
	float slot = floor(clock / period);
	float t = fract(clock / period) * period;
	vec3 r = hash33(vec3(slot, 3.0, 11.0));
	if (t > 0.9 || r.z < 0.35) {
		return vec3(0.0);
	}
	float az = r.x * 6.2831;
	vec3 start = normalize(vec3(cos(az), 0.45 + 0.35 * r.y, sin(az)));
	vec3 tt;
	vec3 bb;
	basis_for(start, tt, bb);
	vec3 dir = normalize(tt - bb * 0.6);
	float travel = t / 0.9;
	vec3 head = normalize(start + dir * 0.35 * travel);
	vec3 rel = d - head;
	float along = dot(rel, -dir);
	float across = length(rel + dir * along);
	float tail = smoothstep(0.16, 0.0, along) * step(0.0, along);
	float line = smoothstep(0.0022, 0.0, across) * tail;
	float fade = sin(travel * 3.14159);
	return vec3(1.0, 0.93, 0.80) * line * fade * 1.6;
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	float up = max(h, 0.0);
	vec3 sun = normalize(sun_dir);

	// Day
	float sun_glow = pow(max(dot(d, sun), 0.0), 6.0);
	vec3 day_zenith = vec3(0.20, 0.42, 0.84);
	vec3 day_horizon = vec3(0.70, 0.82, 0.93);
	vec3 day = mix(day_horizon, day_zenith, smoothstep(0.0, 0.55, up));
	day += vec3(0.98, 0.86, 0.66) * sun_glow * 0.35;
	day += vec3(1.0, 0.95, 0.82) * smoothstep(0.9993, 0.9997, dot(d, sun));
	// Soft puffy clouds, posterized a touch so they read as faceted.
	vec2 cuv = d.xz / max(h + 0.12, 0.05);
	float c = fbm(vec3(cuv * 0.55 + vec2(clock * 0.004, 0.0), 2.0));
	float cloud = smoothstep(0.44, 0.64, c) * smoothstep(0.02, 0.18, h);
	float shade = floor((0.7 + 0.6 * fbm(vec3(cuv * 1.3, 5.0))) * 4.0) / 4.0;
	day = mix(day, vec3(1.0, 0.98, 0.95) * mix(0.82, 1.0, shade), cloud * 0.9);

	// Dusk (the original first-evening palette, sun-relative)
	float sunset = pow(max(dot(normalize(vec3(sun.x, 0.03, sun.z)), d), 0.0), 4.0);
	vec3 dusk_h = mix(vec3(0.52, 0.47, 0.58), vec3(0.90, 0.57, 0.53), sunset);
	vec3 dusk_col = mix(dusk_h, vec3(0.19, 0.20, 0.34), smoothstep(0.0, 0.68, up));
	float wave = sin(d.x * 17.0 + d.z * 9.0) * 0.011 + sin(d.x * 39.0 - d.z * 21.0) * 0.007;
	dusk_col += (1.0 - smoothstep(0.008, 0.040, abs(up - 0.13 - wave))) * sunset * vec3(0.075, 0.032, 0.026);

	vec3 col = mix(day, dusk_col, dusk);

	// Night: deep blue-violet, never pitch black.
	vec3 s = rotate_y(d, spin);
	vec3 night_col = mix(vec3(0.17, 0.16, 0.36), vec3(0.06, 0.06, 0.18), smoothstep(0.0, 0.7, up));
	vec3 gal_n = normalize(vec3(0.35, 0.55, 0.76));
	float g = dot(s, gal_n);
	float band = exp(-g * g / 0.022);
	float dust = fbm(s * 5.0 + 3.0);
	float clump = fbm(s * 11.0 + 8.0);
	vec3 gal = mix(vec3(0.45, 0.22, 0.62), vec3(0.18, 0.46, 0.60), smoothstep(0.35, 0.65, fbm(s * 3.0)));
	gal = mix(gal, vec3(0.86, 0.42, 0.62), smoothstep(0.55, 0.8, clump) * 0.6);
	gal = mix(gal, vec3(1.0, 0.82, 0.52), exp(-g * g / 0.0025) * smoothstep(0.45, 0.75, clump));
	float lanes = smoothstep(0.45, 0.6, dust) * exp(-g * g / 0.004);
	night_col += gal * band * (0.55 + 0.65 * clump) * (1.0 - 0.7 * lanes) * smoothstep(-0.05, 0.25, h);
	vec3 st = stars(s, 90.0, 0.55, 0.14) + stars(s, 170.0, 0.35 + 0.6 * band, 0.22) * 0.7 + stars(s, 38.0, 0.18, 0.07) * 1.8;
	night_col += st * smoothstep(-0.02, 0.12, h) * (1.0 - 0.6 * lanes);
	// Aurora curtains to the north.
	float az = atan(d.x, -d.z);
	float curtain = fbm(vec3(az * 3.0, clock * 0.03, 1.0));
	float rays = 0.6 + 0.4 * sin(az * 60.0 + curtain * 12.0);
	float aur = smoothstep(0.08, 0.22, h) * (1.0 - smoothstep(0.25, 0.6, h)) * smoothstep(0.45, 0.75, curtain) * smoothstep(0.2, 0.9, -d.z);
	night_col += mix(vec3(0.10, 0.75, 0.50), vec3(0.45, 0.25, 0.75), smoothstep(0.15, 0.45, h)) * aur * rays * aurora * 0.55;
	night_col += shooting_star(d) * smoothstep(0.05, 0.2, h);
	vec3 m = normalize(moon_dir);
	night_col += vec3(0.55, 0.58, 0.85) * pow(max(dot(d, m), 0.0), 40.0) * 0.4;

	col = mix(col, night_col, night);

	vec4 planet = ringed_planet(d);
	col = mix(col, planet.rgb, planet.a * mix(0.25, 1.0, night) * smoothstep(-0.01, 0.03, h));
	vec4 moon = bitten_moon(d, m);
	col = mix(col, moon.rgb, moon.a * night * smoothstep(-0.02, 0.02, h));

	COLOR = col;
}
