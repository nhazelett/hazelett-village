shader_type spatial;
render_mode cull_disabled;
uniform mat4 chest;

void vertex(){
	float weight = 0.92*(1.0-smoothstep(1.33,1.59,VERTEX.y));
	VERTEX = mix(VERTEX,(chest*vec4(VERTEX,1.0)).xyz,weight);
	NORMAL = normalize(mix(NORMAL,mat3(chest)*NORMAL,weight));
}
void fragment(){
	ALBEDO = COLOR.rgb;
	ROUGHNESS = .74;
}
