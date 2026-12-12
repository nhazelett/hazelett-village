shader_type canvas_item;
// Keep the frame and mountains still. A low, irregular pool of light reaches
// the floorboards below the lantern, with a few tiny sparks in the distance.
void fragment() {
	vec4 plate = texture(TEXTURE,UV);
	float f = .82 + .08*sin(TIME*4.9) + .09*sin(TIME*2.43) + .035*cos(TIME*8.8);
	vec2 l = (UV-vec2(.176,.265))*vec2(1.38,1.);
	float light = exp(-dot(l,l)*86.)*.22;
	vec2 spot = (UV-vec2(.239,.85))*vec2(.58,1.);
	light += .091*exp(-dot(spot,spot)*100.);
	vec2 q = vec2(UV.x,UV.y+.023*sin(TIME*.44+UV.x*35.)+TIME*.011)*vec2(15.,10.);
	vec2 cell = floor(q);
	float seed = fract(sin(dot(cell,vec2(13.851,78.23)))*1426.56);
	float spark = max(0.,sin(seed*74.+TIME*1.31)) * (1.-smoothstep(.004,.037,length(fract(q)-vec2(.18+.6*seed,.4+.15*cos(TIME+seed*11.)))));
	light += spark*smoothstep(.37,.59,UV.y)*(1.-smoothstep(.65,.74,UV.y));
	COLOR = vec4(plate.rgb + vec3(1.,.62,.21)*light*f,1.);
}
