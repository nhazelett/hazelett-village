shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled, shadows_disabled;

// Only the moving wave front samples the backdrop. The centre stays open.
uniform sampler2D backdrop : hint_screen_texture, repeat_disable, filter_linear;
uniform float progress = 0.0;
uniform float strength = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = max(0.0001, length(p));
	float a = atan(p.y, p.x + 0.00001);
	float t = progress;
	float speed = 1.0 - pow(1.0 - t, 2.45);
	float radius = 0.12 + 0.765 * speed;
	float edge = 0.5 + 0.29*sin(5.0*a - 3.0*t) + 0.15*cos(11.0*a + 5.0*t) + 0.06*sin(33.0*a);
	float d = r - radius + 0.024 * (edge - 0.5);
	float aa = min(0.03, fwidth(r) * 0.60);
	float stroke = 1.0 - smoothstep(0.005, 0.016 + aa + edge*0.013, abs(d));
	float echo = (1.0 - smoothstep(0.002, 0.011 + aa, abs(d + 0.075 + t*0.055))) * smoothstep(0.51, 0.81, edge);
	float warm = exp(-22.0*abs(d));
	float air = exp(-270.0 * d*d);
	float broken = smoothstep(0.10 + t*0.54, 0.39 + t*0.53, edge);
	float glint = max(stroke * broken, echo*0.67);
	float opacity = max(glint, warm*0.56*(0.26+0.74*broken));
	float warp = 1.0 - smoothstep(0.08, 0.70, t);
	vec2 shift = vec2(p.x,-p.y)/r * sign(d) * air * 3.2 * warp / VIEWPORT_SIZE;
	vec3 glass = textureLod(backdrop, SCREEN_UV + shift, 0.0).rgb;
	vec3 gold = mix(vec3(1.0,0.51,0.036),vec3(1.0,0.98,0.73), glint);
	ALBEDO = mix(glass, gold, clamp(opacity*1.5,0.0,1.0));
	ALPHA = max(opacity,air*warp*0.85) * (1.0-smoothstep(0.42,0.98,t)) * strength;
}
