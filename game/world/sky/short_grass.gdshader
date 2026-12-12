shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://world/sky/pasture.gdshaderinc"

// Opaque, two-sided triangles. Keep their lighting close to the turf so
// looking against the wind doesn't turn half the blades black.
varying vec3 up;
varying vec3 blade;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float duff = textureLod(roots, base.xz / valley_size + .5, 0.0).r;
	float fade = 1.0 - smoothstep(7.0,14.5,distance(base, CAMERA_POSITION_WORLD));
	fade *= 1.0 - smoothstep(.18,.88,duff);
	float hills = textureLod(detail, base.xz/155.0, 0.0).r;
	float patch = textureLod(detail, base.xz/29.0 + .32, 0.0).r;
	float woods = canopy(base.xz);
	vec3 ground = pasture(hills, patch, woods);
	blade = ground * mix(vec3(.855,.86,.84),vec3(1.26,1.205,1.13),COLOR.r);
	blade += vec3(.035,.021,-.015) * COLOR.g;
	blade *= 1.0-.32*duff;
	blade = pow(blade, vec3(2.2));
	up = mat3(VIEW_MATRIX) * normalize(MODEL_NORMAL_MATRIX * NORMAL);
	// Collapse whole fans into the surface before their cell is recycled.
	VERTEX *= fade;
	float ripple = sin(1.9*TIME + dot(base.xz,vec2(.84,.46)));
	float gust = .55+.45*sin(.88*TIME + dot(base.xz,vec2(.29,.17)));
	vec3 breeze = vec3(1.0,0.0,.38) * (ripple*gust*.18+.058);
	VERTEX += (breeze * mat3(MODEL_MATRIX)) * max(0.0,VERTEX.y);
}

void fragment() {
	NORMAL = normalize(up);
	ALBEDO = blade;
	ROUGHNESS = 1.0;
}
