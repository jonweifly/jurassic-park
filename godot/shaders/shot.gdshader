shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform float progress = 0.0;
uniform float span;
uniform bool electric;
uniform bool bow;
uniform vec4 tint : source_color;
varying float along;

void vertex() {
	float t = clamp(progress, 0.0, 1.0);
	if (UV.x < 1.5) {
		along = -VERTEX.z;
		VERTEX.z *= span;
		if (electric) {
			VERTEX.xy += sin(along * 27.0 + t * 23.0) * sin(along * 3.141593) * vec2(0.08, 0.15);
		}
	} else if (UV.x < 2.5) {
		VERTEX *= 0.08 + t * (2.0 - t);
		VERTEX.z -= span;
	} else {
		VERTEX *= 1.0 - t;
	}
}

void fragment() {
	float t = clamp(progress, 0.0, 1.0);
	float fade = 1.0 - smoothstep(0.18, 1.0, t);
	float width = 1.0 - abs(UV.y * 2.0 - 1.0);
	vec3 color = tint.rgb;
	if (UV.x < 1.5) {
		float head = min(1.0, t * (bow ? 2.5 : 5.0) + 0.10);
		float wake = head - along;
		float trail = smoothstep(-0.025, 0.0, wake) * (1.0 - smoothstep(0.0, 0.48, wake));
		if (electric) {
			fade *= 0.72 + 0.28 * cos(t * 25.0);
		} else {
			fade *= (0.24 + 0.76 * trail) * (1.0 - smoothstep(0.42, 0.78, t));
		}
		if (UV.x < 0.5) {
			color = mix(color, vec3(1.0), 0.48);
		} else {
			fade *= width * width * 0.32;
		}
	} else if (UV.x < 2.5) {
		fade *= (1.0 - UV2.x) * width * 1.8;
		if (!electric) { fade *= smoothstep(0.04, bow ? 0.36 : 0.16, t); }
	} else {
		fade *= width * (1.0 - smoothstep(0.05, 0.40, t)) * (bow ? 0.30 : 1.0);
	}
	ALBEDO = color;
	ALPHA = clamp(fade, 0.0, 1.0);
}
