shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 team_color : source_color = vec4(0.28, 0.62, 0.61, 1.0);
uniform vec4 gold_color : source_color = vec4(0.78, 0.64, 0.42, 1.0);
uniform float visibility : hint_range(0.0, 1.0) = 1.0;
uniform float face_opacity = 0.18;
uniform float edge_opacity = 0.36;
uniform float glass_roughness = 0.12;
uniform float roughness_shift = 0.0;
uniform vec2 inlay_radii = vec2(0.60, 0.79);
uniform float inlay_width = 0.052;
varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

float band(float radius, float centre, float width, float aa) {
	return 1.0 - smoothstep(width * 0.5 - aa, width * 0.5 + aa, abs(radius - centre));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float facing = clamp(dot(n, v), 0.0, 1.0);
	float radial = sqrt(max(0.0, 1.0 - facing * facing));
	float aa = max(fwidth(radial), 0.0015);
	float gold = band(radial, inlay_radii.x, inlay_width, aa);
	if (inlay_radii.y > 0.0) {
		gold = max(gold, band(radial, inlay_radii.y, inlay_width, aa));
	}
	// View-normal bands on a real sphere, not planar rings or billboard artwork.
	// A dark lip and subtle bevel put the inlay inside the glass silhouette.
	float lip = band(radial, inlay_radii.x, inlay_width + 0.012, aa);
	if (inlay_radii.y > 0.0) {
		lip = max(lip, band(radial, inlay_radii.y, inlay_width + 0.012, aa));
	}
	float centre = inlay_radii.x;
	if (inlay_radii.y > 0.0 && abs(radial - inlay_radii.y) < abs(radial - centre)) {
		centre = inlay_radii.y;
	}
	float bevel = clamp((radial - centre) / (inlay_width * 0.65), -0.85, 0.85);
	vec3 outward = normalize(n - v * facing + vec3(0.00001));
	vec3 inlay_normal = normalize(v * sqrt(1.0 - bevel * bevel) + outward * bevel);
	NORMAL = normalize(mix(n, inlay_normal, gold));
	float patina = sin(local_position.x * 38.0 + sin(local_position.y * 23.0))
		* sin(local_position.z * 31.0 + local_position.y * 11.0);
	vec3 aged_gold = gold_color.rgb * (0.84 + 0.10 * patina);
	vec3 glass_tint = mix(vec3(0.12, 0.18, 0.19), team_color.rgb * 0.45, 0.24);
	float fresnel = pow(1.0 - facing, 3.0);
	ALBEDO = mix(glass_tint, gold_color.rgb * 0.20, lip);
	ALBEDO = mix(ALBEDO, aged_gold, gold);
	METALLIC = gold * 0.90;
	ROUGHNESS = mix(clamp(glass_roughness + roughness_shift * 0.25, 0.06, 0.30), 0.29 + patina * 0.035, gold);
	SPECULAR = 0.65;
	// A restrained sky reflection approximation confined to the glass material.
	// No screen refraction, scene edits, per-piece lights, or emissive gold.
	vec3 reflected = reflect(-v, n);
	vec3 world_reflected = (INV_VIEW_MATRIX * vec4(reflected, 0.0)).xyz;
	float sky = smoothstep(-0.15, 0.7, world_reflected.y);
	vec3 reflection = mix(vec3(0.025, 0.040, 0.038), vec3(0.42, 0.52, 0.59), sky);
	float softbox = pow(max(dot(world_reflected, normalize(vec3(-0.45, 0.8, 0.4))), 0.0), 28.0);
	float highlight = pow(max(dot(world_reflected, normalize(vec3(-0.45, 0.8, 0.4))), 0.0), 130.0);
	reflection += vec3(0.85, 0.88, 0.82) * softbox;
	EMISSION = (reflection * (0.20 + fresnel * 0.9) + vec3(highlight * 0.65)) * (1.0 - lip);
	float glass_alpha = face_opacity * (0.6 + sky * 0.4) + fresnel * edge_opacity + softbox * 0.32;
	ALPHA = mix(glass_alpha, 1.0, lip) * visibility;
}
