shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 team_color : source_color = vec4(0.28, 0.62, 0.61, 1.0);
uniform float visibility : hint_range(0.0, 1.0) = 1.0;
uniform float jade_roughness = 0.30;
uniform float roughness_shift = 0.0;
uniform float shade = 1.0;
uniform float core_glow = 0.0;
varying vec3 local_position;

float hash3(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float mineral(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1,0,0)), f.x),
		mix(hash3(i + vec3(0,1,0)), hash3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0,0,1)), hash3(i + vec3(1,0,1)), f.x),
		mix(hash3(i + vec3(0,1,1)), hash3(i + vec3(1,1,1)), f.x), f.y), f.z);
}

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	// Object-space mineral clouds: no UV seams, symbols or animated texture crawl.
	float cloud = mineral(local_position * 3.1 + vec3(7.1, 2.8, 4.6));
	float grain = mineral(local_position * 12.0 + vec3(cloud * 1.4));
	float pattern = cloud * 0.82 + grain * 0.18;
	vec3 jade = team_color.rgb * shade * mix(0.42, 0.72, pattern);
	float facing = max(dot(normalize(NORMAL), normalize(VIEW)), 0.0);
	ALBEDO = mix(jade, team_color.rgb * 0.65 + vec3(0.3), core_glow * 0.35);
	ROUGHNESS = clamp(jade_roughness + roughness_shift + (pattern - 0.5) * 0.06, 0.16, 0.7);
	METALLIC = 0.0;
	SPECULAR = 0.48;
	// Only the cannon has emission, concentrated in its small core, with no bloom dependency.
	EMISSION = core_glow * (team_color.rgb * 0.8 + vec3(0.65)) * (0.18 + 1.5 * pow(facing, 5.0));
	ALPHA = visibility;
}
