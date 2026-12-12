shader_type spatial;
uniform sampler2D texture_map : source_color;
uniform vec3 color : source_color;
uniform int style;
void fragment() {
	// Mask only the old scalp. The eyebrow triangles share its material.
	if (UV2.x<.5 && (style==0 || (style==1 && UV2.y>1.74))) {
		discard;
	}
	// Keep texture detail, removing the source dye. All hair uses the
	// same swatch and limited range around the neutral grey midpoint.
	vec3 texel = texture(texture_map,UV).rgb;
	float luma = dot(texel,vec3(.2126,.7152,.0722));
	float grey = OUTPUT_IS_SRGB ? luma : sqrt(max(luma,0.));
	float detail = clamp(1.+.65*(grey-.56),.76,1.19);
	ALBEDO = color * (OUTPUT_IS_SRGB ? detail : detail*detail);
	ROUGHNESS = .94;
}
