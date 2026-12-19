shader_type spatial;
render_mode cull_disabled;
uniform vec4 tint : source_color = vec4(0.28,0.40,0.22,1.0);
uniform bool vertex_color = false;
uniform bool leaf_detail = false;
uniform bool fronds = false;
uniform float wetness = 0.0;
#include "res://shaders/foliage_common.gdshaderinc"
varying float height_tint;
varying vec3 foliage_position;
varying flat float camera_pass;
varying float leaf_variation;
varying float canopy_top;
void vertex() {
	camera_pass = distance(INV_VIEW_MATRIX[3].xyz,camera_world_position) < 0.05 ? 1.0 : 0.0;
	VERTEX = wind_vertex(VERTEX,MODEL_MATRIX,TIME);
	foliage_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	// Botanical canopies span roughly 2.7 to 4.2 metres in mesh space.
	// Relative height keeps the same gradation across the two forest LODs.
	height_tint = leaf_detail ? mix(.76,1.16,smoothstep(2.55,4.27,VERTEX.y)) : 1.0;
	canopy_top = clamp((MODEL_NORMAL_MATRIX * NORMAL).y*.5+.5,0.0,1.0);
	leaf_variation = sin(MODEL_MATRIX[3].x*.73 + MODEL_MATRIX[3].z*.41)*.065 + sin(foliage_position.z*1.7)*.02;
	// A second, slower world-space variation keeps nearby tree crowns from
	// reading as cloned cards while preserving the authored family colours.
	leaf_variation += sin(foliage_position.x*.19 + foliage_position.z*.13)*.018;
}
void fragment() {
	if (camera_pass > 0.5 && screen_pattern(FRAGCOORD.xy) > canopy_coverage(foliage_position)) { discard; }
	vec3 base = (vertex_color ? COLOR.rgb : tint.rgb)*height_tint;
	float canopy_light = smoothstep(.18,.82,canopy_top);
	ALBEDO = base * vec3(.91+leaf_variation+canopy_light*.018, .98+leaf_variation+canopy_light*.026, .94+leaf_variation*.72);
	if (fronds) {
		// The two sides of an arching leaf both receive light from the sky.
		vec3 up = (VIEW_MATRIX * vec4(0.0,1.0,0.0,0.0)).xyz;
		NORMAL = normalize(mix(NORMAL,up,.43));
		ALBEDO *= mix(vec3(.71,.84,1.02),vec3(.96,.93,.82),clamp(.50+leaf_variation*5.0,0.0,1.0));
	}
	if (leaf_detail) {
		// Colour varies by crown rather than fragment noise. Keep dark
		// underleaves blue-green and let the uppermost fans catch warm light.
		float sunward = clamp(canopy_light*.56 + (height_tint-.76)*1.10 + leaf_variation*1.4,0.0,1.0);
		ALBEDO *= mix(vec3(.66,.90,1.08),vec3(1.19,1.09,.83),sunward);
		// Broad normals tame thin double-sided leaf cards at tactical distance.
		vec3 up = (VIEW_MATRIX * vec4(0.0,1.0,0.0,0.0)).xyz;
		NORMAL = normalize(mix(NORMAL,up,.23+sunward*.14));
		vec2 leaf_uv = (fract(UV*4.0)-vec2(.06))/.88;
		float vein = 1.0-smoothstep(.015,.05,abs(leaf_uv.y-.5));
		float ribs = sin((leaf_uv.x-abs(leaf_uv.y-.5)*.55)*65.0);
		float fade = 1.0-smoothstep(.03,.16,length(fwidth(leaf_uv)));
		ALBEDO *= 1.0 + (vein*.10+ribs*.025)*fade;
	}
	// A wet canopy darkens slightly and catches a restrained cool highlight.
	ALBEDO *= 1.0-wetness*.055;
	ROUGHNESS = mix(.89,.53,wetness*.83);
	SPECULAR = .045 + wetness*.19;
}
