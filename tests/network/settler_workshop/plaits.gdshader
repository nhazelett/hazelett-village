shader_type spatial;
render_mode cull_disabled;
uniform mat4 chest;
uniform vec3 swing;

void vertex(){
	float weight = 1.0-smoothstep(1.445,1.59,VERTEX.y);
	VERTEX = mix(VERTEX,(chest*vec4(VERTEX,1.0)).xyz,weight);
	VERTEX += swing * (1.0-smoothstep(1.31,1.56,VERTEX.y));
	NORMAL = normalize(mix(NORMAL,mat3(chest)*NORMAL,weight));
}
void fragment(){
	ALBEDO = COLOR.rgb;
	ROUGHNESS = .74;
}
