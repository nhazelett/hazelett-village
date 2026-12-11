shader_type spatial;
render_mode cull_disabled;
uniform sampler2D paint : source_color, filter_linear_mipmap;
uniform vec3 pigment : source_color;
uniform int region;
uniform int style;

float line(vec2 p, vec2 center, vec2 radii) {
	return 1.0 - smoothstep(.65, 1.0, length((p-center)/radii));
}

void fragment() {
	vec3 base = texture(paint, UV).rgb;
	vec3 color = base;
	if (region == 2) {
		// The iris shares a texture with the whites and the catchlight.
		float iris = (1.-smoothstep(.4,.84,base.b))*(1.0-smoothstep(.079,.092,distance(UV,vec2(.5))));
		color = mix(base, pigment * clamp(base.r*(OUTPUT_IS_SRGB?2.8:7.0),0.,1.35),iris);
	} else {
		color = base * pigment / (OUTPUT_IS_SRGB ? vec3(.86,.67,.52) : vec3(.72,.39,.22));
		if (region == 1 && UV2.y>1.5) {
			vec2 p = vec2(abs(UV2.x), UV2.y-1.70);
			float cheek = line(p,vec2(.043,-.035),vec2(.027,.019));
			if (style == 3) {
				float speck = fract(sin(dot(floor(UV2*419.), vec2(41.5,33.7)))*718.13);
				vec2 dot_center = fract(UV2*419.)-.5;
				float spot = 1.-smoothstep(.12,.36,length(dot_center));
				color *= 1.0 - cheek * step(.83,speck)*spot*.29;
			}
			if (style == 4) {
				color *= 1.0-.23*line(p,vec2(.033,-.019),vec2(.016,.002));
				for (int i=0; i<3; i++) {
					color *= 1.0-.22*line(p,vec2(.006,.038+.006*float(i)),vec2(.036,.0012));
				}
			}

		}
	}
	ALBEDO = clamp(color,vec3(0.),vec3(1.));
	ROUGHNESS = .92;
}
