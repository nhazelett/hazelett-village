shader_type spatial;
uniform sampler2D texture_map : source_color;
uniform vec3 color : source_color;
uniform int style;
void fragment() {
	// A custom hair piece hides only the scalp. Original brows remain.
	if (UV2.x<.5 && (style==0 || (style==1 && UV2.y>1.74))) {
		discard;
	}
	ALBEDO = texture(texture_map,UV).rgb*color;
	ROUGHNESS = .94;
}
