shader_type spatial;
render_mode cull_disabled;
uniform mat4 chest;
uniform vec2 swing;

void vertex(){
	float weight = 1.0-smoothstep(1.445,1.59,VERTEX.y);
	VERTEX = mix(VERTEX,(chest*vec4(VERTEX,1.0)).xyz,weight);
	VERTEX.xy += swing * (1.0-smoothstep(1.29,1.48,VERTEX.y));
	NORMAL = normalize(mix(NORMAL,mat3(chest)*NORMAL,weight));
}
void fragment(){
	ALBEDO = COLOR.rgb;
	ROUGHNESS = .74;
}
