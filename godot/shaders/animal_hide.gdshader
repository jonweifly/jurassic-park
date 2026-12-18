shader_type spatial;
render_mode cull_disabled;

// The original GLB uses seven skin tiles in a shared 4 x 4 atlas. Preserve
// enamel, eyes, membranes and claws, even when they share a surface with skin.
uniform sampler2D hide_albedo : source_color, filter_linear_mipmap;
uniform sampler2D hide_normal : hint_normal, filter_linear_mipmap;
uniform sampler2D hide_roughness : hint_default_white, filter_linear_mipmap;
uniform vec4 hide_color : source_color;
uniform vec4 crest_color : source_color;
uniform float bars;

void fragment() {
	vec3 albedo = texture(hide_albedo, UV).rgb;
	vec2 cell = vec2(UV.x, 1.0 - UV.y) * 4.0;
	float tile = dot(floor(cell), vec2(1.0, 4.0));
	vec2 st = (fract(cell) - 0.06) / 0.88;

	if (tile >= 1.0 && tile <= 7.0) {
		// The rings for the torso, skull and tail run lengthwise along V.
		// The raised centre of each ring sits at U=.25. The marks are bound
		// to the UVs so they flex with attack and locomotion poses.
		float flank = sin(st.x * 6.2831853);
		float dorsal = smoothstep(0.06, 0.95, flank);
		float bend = sin(st.y * 13.0 + 0.8 * flank);
		float phase = (st.y * bars - flank * 0.4 + 0.12 * bend) * 6.2831853;
		float markings = smoothstep(0.16, 0.82, cos(phase)) * dorsal;
		float ridge = smoothstep(0.84, 1.0, flank - 0.025 * bend);
		float scales = dot(albedo, vec3(0.30, 0.55, 0.15));
		vec3 pigment = mix(hide_color.rgb, crest_color.rgb, 0.7 * ridge);
		pigment *= 1.0 - 0.64 * markings;
		// The compatibility renderer samples the source atlas in sRGB.
		// Leave room for direct sunlight on pale, upward-facing ridges.
		float relief = OUTPUT_IS_SRGB ? (0.39 + 1.12 * scales) : (0.45 + 2.95 * scales);
		albedo = 0.24 * albedo + 0.82 * pigment * relief;
	} else if (tile == 13.0 || tile == 14.0) {
		albedo = mix(albedo, crest_color.rgb, 0.42);
	}
	// A soft sky reflection helps separate dark animals from shaded leaves.
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	float edge = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	float sky = smoothstep(-0.4, 0.55, (INV_VIEW_MATRIX * vec4(n, 0.0)).y);
	ALBEDO = albedo;
	EMISSION = vec3(0.065, 0.096, 0.10) * edge * edge * sky;
	NORMAL_MAP = texture(hide_normal, UV).rgb;
	NORMAL_MAP_DEPTH = 0.48;
	ROUGHNESS = clamp(texture(hide_roughness, UV).r * 0.88, 0.32, 0.90);
	SPECULAR = 0.30;
}
