shader_type spatial;
// A10 meadow ground: painterly grass patches, wildflower specks, a worn clearing
// around the Hearth and soft dirt paths along the wagon road. All world-space.

uniform sampler2D reserve_map : filter_linear, repeat_disable;
uniform vec4 reserve_uv = vec4(0.0);
uniform bool surveying = false;
uniform bool unveiled = false;
uniform vec4 home_rect = vec4(0.0);
uniform bool home_free = false;
uniform vec2 path_points[24];
uniform bool old_lane = false;
uniform vec2 lane_points[24];
uniform int path_count = 0;
uniform float path_width = 1.15;
uniform float clearing_radius = 6.6;
uniform vec2 trail_points[24];
uniform int trail_count;
uniform float trail_width;
uniform vec4 trail_bounds;
uniform vec4 wood_bounds;
uniform float wood_edge;
uniform vec4 wood_tint;

varying vec3 world_pos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec2(5.3, 1.7);
		a *= 0.5;
	}
	return v;
}

float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 0.0001), 0.0, 1.0);
	return length(p - a - ab * t);
}

vec3 to_linear(vec3 c) {
	return pow(c, vec3(2.2));
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float far = length(p - CAMERA_POSITION_WORLD.xz);
	// Grass: three greens in broad soft patches, warmer on rises.
	float big = fbm(p * 0.035);
	float mid = fbm(p * 0.16 + 7.0);
	vec3 deep = vec3(0.30, 0.40, 0.22);
	vec3 meadow = vec3(0.45, 0.54, 0.29);
	vec3 sun = vec3(0.62, 0.66, 0.33);
	vec3 grass = mix(deep, meadow, smoothstep(0.3, 0.6, big));
	grass = mix(grass, sun, smoothstep(0.55, 0.8, mid) * 0.55);
	grass *= 0.92 + 0.16 * vnoise(p * 1.7);
	// Wildflower specks (fade out with distance so they never shimmer).
	vec2 cell = floor(p * 2.2);
	float h = hash12(cell);
	vec2 spot = (cell + 0.25 + 0.5 * vec2(hash12(cell + 3.1), hash12(cell + 8.7))) / 2.2;
	float flower = step(0.86, h) * smoothstep(0.075, 0.035, length(p - spot)) * (1.0 - smoothstep(10.0, 22.0, far));
	flower *= smoothstep(0.45, 0.6, fbm(p * 0.09 + 3.0));
	vec3 petal = h > 0.96 ? vec3(0.95, 0.93, 0.86) : (h > 0.91 ? vec3(0.98, 0.80, 0.30) : vec3(0.72, 0.62, 0.92));
	vec3 col = mix(grass, petal, flower);
	vec2 inset = min(p - wood_bounds.xy, wood_bounds.zw - p);
	float woods = smoothstep(0.0, wood_edge, min(inset.x, inset.y));
	col = mix(col, mix(grass, wood_tint.rgb, 0.62), woods);
	// Paths and the Hearth clearing: packed earth with soft ragged edges.
	float d = 1e5;
	for (int i = 0; i < 23; i++) {
		if (i + 1 >= path_count) {
			break;
		}
		d = min(d, seg_dist(p, path_points[i], path_points[i + 1]));
	}
	if (old_lane && unveiled && abs(p.x) < 14.0 && p.y >= 0.0 && p.y <= 74.0) {
		int k = clamp(int(p.y * 0.5), 0, 22);
		float center = mix(lane_points[k].x, lane_points[k+1].x, clamp(p.y * 0.5 - float(k), 0.0, 1.0));
		d = min(d, length(vec2(p.x - center, max(0.0, p.y - 72.0))));
	}
	float edge_noise = (fbm(p * 0.9) - 0.5) * 0.7;
	float path = 1.0 - smoothstep(path_width * 0.55, path_width + 0.15, d + edge_noise);
	// Keep distant pixels on the original wagon-road path pipeline.
	if (all(greaterThan(p,trail_bounds.xy)) && all(lessThan(p,trail_bounds.zw))) {
		float trail_dist = 1e5;
		for (int i = 0; i < 23; i++) {
			if (i + 1 >= trail_count) { break; }
			trail_dist = min(trail_dist, seg_dist(p, trail_points[i], trail_points[i + 1]));
		}
		path = max(path, 1.0 - smoothstep(trail_width * 0.49, trail_width + 0.3, trail_dist + edge_noise));
	}
	float clearing = 1.0 - smoothstep(clearing_radius - 1.2, clearing_radius + 0.6, length(p) + edge_noise * 1.6);
	float wear = max(path, clearing);
	vec3 dirt = mix(vec3(0.50, 0.43, 0.33), vec3(0.62, 0.55, 0.43), vnoise(p * 2.3) * 0.7 + fbm(p * 0.4) * 0.3);
	// Wheel ruts along the road, pebble flecks everywhere on dirt.
	float ruts = (1.0 - smoothstep(0.08, 0.2, abs(d - 0.55))) * path * (1.0 - clearing);
	dirt *= 1.0 - 0.18 * ruts;
	vec2 fc = floor(p * 5.0);
	vec2 fspot = (fc + 0.3 + 0.4 * vec2(hash12(fc + 1.3), hash12(fc + 4.1))) / 5.0;
	float fleck = step(0.8, hash12(fc)) * smoothstep(0.035, 0.02, length(p - fspot)) * (1.0 - smoothstep(6.0, 14.0, far));
	dirt = mix(dirt, vec3(0.70, 0.67, 0.62), fleck * 0.5);
	// Grass fringe: a darker, lusher rim right at the edge of worn ground.
	float rim = smoothstep(0.0, 0.35, wear) * (1.0 - smoothstep(0.35, 0.8, wear));
	col = mix(col * (1.0 - 0.18 * rim), dirt, smoothstep(0.35, 0.75, wear));
	if ((unveiled || surveying) && reserve_uv.z > 0.0) {
		vec2 uv = (p - reserve_uv.xy) * reserve_uv.zw;
		float inside = texture(reserve_map,uv).r;
		if (inside > 0.0) {
			vec2 step_uv = reserve_uv.zw * 0.32;
			float inner = min(min(texture(reserve_map,uv+vec2(step_uv.x,0)).r, texture(reserve_map,uv-vec2(step_uv.x,0)).r),
				min(texture(reserve_map,uv+vec2(0,step_uv.y)).r, texture(reserve_map,uv-vec2(0,step_uv.y)).r));
			vec3 lawn = col * vec3(0.87,1.08,0.94) * (0.97 + 0.06 * sin(p.y * 2.5));
			col = mix(col,surveying ? mix(col,vec3(0.71,0.33,0.2),0.32) : lawn,inside*(1.0-wear));
			col = mix(col,vec3(0.92,0.76,0.45),inside*(1.0-inner)*0.89);
		}
	}
	if (home_rect.z > home_rect.x) {
		vec2 side = min(p-home_rect.xy,home_rect.zw-p);
		float margin = min(side.x,side.y);
		if (margin >= 0.0) {
			col = mix(col,home_free ? vec3(0.41,0.90,0.65) : vec3(1.0,0.36,0.27), margin < 0.20 ? 0.96 : 0.18);
		}
	}
	vec3 bank = mix(vec3(.39,.34,.26),vec3(.67,.60,.43),mid+.16*vnoise(p*2.6));
	ALBEDO = to_linear(mix(bank,col,COLOR.a));
	ROUGHNESS = 1.0;
}
