shader_type spatial;
// Painted turf, warm wheel-worn lanes and cooler footpaths. All distances are metres.
#include "res://world/sky/pasture.gdshaderinc"

uniform vec2 path_points[24];
uniform int path_count = 0;
uniform float path_width = 1.15;
uniform float clearing_radius = 6.6;
uniform vec2 trail_points[24];
uniform int trail_count;
uniform float trail_width;
uniform vec4 trail_bounds;
// Dirt footpaths to the landmarks (world/data/land.json): one segment per entry.
uniform vec4 lane_segs[64];
uniform int lane_count = 0;
uniform float lane_width = .95;

varying vec3 world_pos;
varying float slope;

float seg_dist(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 0.0001), 0.0, 1.0);
	return length(p - a - ab * t);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope = 1.0 - NORMAL.y;
}

void fragment() {
	vec2 p = world_pos.xz;
	// Rotate the second set of brush marks so the same clumps and flecks
	// never line up. The first two samples also drive blade colour.
	vec2 turned = mat2(vec2(.8,.6),vec2(-.6,.8)) * p;
	float hills = texture(detail, p / 155.0).r;
	float patch = texture(detail, p / 29.0 + .32).r;
	vec3 brush = texture(detail, turned / 7.3, -.6).rgb;
	vec3 fine = texture(detail, p / 3.1).rgb;
	vec3 grain = texture(detail, turned / 1.46 + .76).rgb;
	float woods = canopy(p);
	vec3 grass = pasture(hills, patch, woods);
	float grass_mark = (fine.g-.46)*.39 + (brush.g-.46)*.20 + (grain.g-.46)*.17;
	grass *= 1.0 + grass_mark + (brush.r-.5)*.24;
	// High, exposed slopes show dry straw and soil, low banks darken at the water.
	float eroded = smoothstep(.10,.41, slope + .16*(patch-.5) + .08*(fine.r-.5));
	vec3 col = mix(grass, vec3(.56,.52,.405)*(.80+.4*brush.r+grass_mark), eroded*.85);
	float root = texture(roots,p/valley_size+.5).r;
	float litter = smoothstep(.12,.87,root + .38*(fine.r-.5) + .23*(brush.r-.5));
	vec3 duff = mix(vec3(.487,.41,.317), vec3(.395,.392,.321), woods);
	col = mix(col,duff*(1.0+grass_mark+.3*(fine.b-.46)),litter) * (1.0-.09*root);
	float d = 1e5;
	for (int i = 0; i < 23; i++) {
		if (i + 1 >= path_count) {
			break;
		}
		d = min(d, seg_dist(p, path_points[i], path_points[i + 1]));
	}
	// Broad wear, then tiny cuts into the verge. Avoid a dark outline
	// around the clearing, especially in the grazing light at dusk.
	float edge = (patch-.5)*.61 + (brush.r-.5)*.54 + (fine.r-.5)*.37 + grass_mark*.38;
	float path = 1.0 - smoothstep(path_width-.39, path_width+.21, d + edge);
	float trail = 0.0;
	if (all(greaterThan(p,trail_bounds.xy)) && all(lessThan(p,trail_bounds.zw))) {
		float trail_dist = 1e5;
		for (int i = 0; i < 23; i++) {
			if (i + 1 >= trail_count) { break; }
			trail_dist = min(trail_dist, seg_dist(p, trail_points[i], trail_points[i + 1]));
		}
		trail = 1.0 - smoothstep(trail_width*.50,trail_width+.12,trail_dist + edge*1.28);
	}
	float lane_dist = 1e5;
	for (int i = 0; i < 64; i++) {
		if (i >= lane_count) { break; }
		lane_dist = min(lane_dist, seg_dist(p, lane_segs[i].xy, lane_segs[i].zw));
	}
	trail = max(trail, 1.0 - smoothstep(lane_width*.5, lane_width+.14, lane_dist + edge*1.4));
	float clearing = 1.0 - smoothstep(clearing_radius-1.15, clearing_radius+.49, length(p)+edge*2.2);
	float wear = max(max(path,trail), clearing);
	float dust = smoothstep(.035,.965,.38*patch+.35*brush.r+.27*fine.r);
	vec3 dirt = mix(vec3(.56,.468,.377),vec3(.697,.611,.512),dust);
	dirt *= mix(vec3(1.0),vec3(.91,.96,.97),woods);
	// Only wagons leave paired compressed tracks. Both tracks break up on
	// firmer soil and merge gradually into the open walking space by the fire.
	float axle = .55 + (patch-.5)*.115 + (brush.r-.5)*.08;
	float softness = smoothstep(.17,.69,.58*brush.r+.42*fine.r);
	float rut = 1.0-smoothstep(.025,.13+.11*softness,abs(d-axle));
	float tracks = path * (1.0-clearing) * (.28+.72*softness);
	dirt *= 1.0 - rut*tracks*.17;
	dirt *= 1.0 + (brush.b-.46)*.22 + (fine.b-.46)*.38 + (grain.b-.46)*.245 + (grain.r-.5)*.075;
	float rim = 4.0*wear*(1.0-wear);
	vec3 straw = mix(vec3(.48,.435,.29),vec3(.69,.635,.39),brush.r);
	col = mix(col,straw*(1.0+grass_mark),rim*.76);
	col = mix(col,dirt,smoothstep(.32,.79,wear));
	// Terrain vertex alpha follows the real channel, including both fords.
	float bank_mix = smoothstep(.05,.95,COLOR.a + (brush.r-.5)*.3);
	vec3 bank = mix(vec3(.40,.35,.285),vec3(.72,.655,.50),smoothstep(.0,.8,COLOR.a));
	bank *= .80+.29*brush.r+.11*fine.r + .45*(fine.b-.46) + .31*(grain.b-.46);
	ALBEDO = pow(max(mix(bank,col,bank_mix),vec3(0.0)),vec3(2.2));
	ROUGHNESS = 1.0;
}
