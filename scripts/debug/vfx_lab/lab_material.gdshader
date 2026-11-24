shader_type spatial;
render_mode unshaded, cull_disabled, depth_prepass_alpha;

instance uniform vec4 tint_alpha : source_color = vec4(1.0);
instance uniform vec4 sculpt_a = vec4(0.0, 1.0, 0.0, 0.0);
instance uniform vec4 sculpt_b = vec4(0.0);
instance uniform vec4 sculpt_c = vec4(0.0, 0.0, 2.0, 0.0);
instance uniform vec4 surface_clock = vec4(0.0);
uniform float deform_axis = 1.0;
uniform int look = 0;
uniform float rim = 0.2;
uniform float bands = 3.0;
uniform float erosion = 0.0;
uniform float noise_scale = 3.0;
uniform bool textured = false;
uniform sampler2D sheet : source_color, filter_linear, repeat_disable;
uniform vec2 sheet_grid = vec2(1.0);
varying vec3 sculpt_position;

vec3 permute_axis(vec3 pos) {
	if (deform_axis < 0.5) {
		return pos.yxz;
	}
	if (deform_axis > 1.5) {
		return pos.xzy;
	}
	return pos;
}

vec3 deform(vec3 input_pos) {
	vec3 pos = permute_axis(input_pos);
	float u = clamp(pos.y + 0.5, 0.0, 1.0);
	float taper = 1.0 - sculpt_a.x * pow(u, sculpt_a.y) - sculpt_a.z * pow(1.0 - u, sculpt_a.y);
	pos.xz *= max(0.005, taper * (1.0 + sculpt_a.w * sin(PI * u)));
	pos.x *= max(0.015, 1.0 - sculpt_b.x);
	float theta = sculpt_b.y * pos.y;
	pos.xz = mat2(vec2(cos(theta), sin(theta)), vec2(-sin(theta), cos(theta))) * pos.xz;
	pos.x += sculpt_b.z * pos.y * pos.y + sculpt_c.x * pos.y + sculpt_c.y * sin(u * TAU * sculpt_c.z);
	pos.y *= max(0.03, 1.0 + sculpt_b.w);
	return permute_axis(pos);
}

void vertex() {
	vec3 source = VERTEX;
	VERTEX = deform(source);
	// Finite differences keep toon bands attached to the deformed mesh.
	vec3 normal = normalize(NORMAL);
	vec3 ref = abs(normal.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 tangent = normalize(cross(ref, normal));
	vec3 binormal = cross(normal, tangent);
	vec3 ta = deform(source + tangent * 0.008) - VERTEX;
	vec3 tb = deform(source + binormal * 0.008) - VERTEX;
	NORMAL = normalize(cross(ta, tb) + normal * 0.00000001);
	sculpt_position = source;
}

float hash_cell(vec3 cell) {
	return fract(sin(dot(cell, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float value_noise(vec3 p) {
	vec3 v = floor(p);
	vec3 f = fract(p);
	f *= f * (3.0 - 2.0 * f);
	float a = mix(hash_cell(v), hash_cell(v + vec3(1.0, 0.0, 0.0)), f.x);
	float b = mix(hash_cell(v + vec3(0.0, 1.0, 0.0)), hash_cell(v + vec3(1.0, 1.0, 0.0)), f.x);
	float c = mix(hash_cell(v + vec3(0.0, 0.0, 1.0)), hash_cell(v + vec3(1.0, 0.0, 1.0)), f.x);
	float d = mix(hash_cell(v + vec3(0.0, 1.0, 1.0)), hash_cell(v + vec3(1.0, 1.0, 1.0)), f.x);
	return mix(mix(a, b, f.y), mix(c, d, f.y), f.z);
}

void fragment() {
	vec4 paint = tint_alpha;
	if (textured) {
		float frame = min(floor(surface_clock.y * sheet_grid.x * sheet_grid.y), sheet_grid.x * sheet_grid.y - 1.0);
		vec2 slot = vec2(mod(frame, sheet_grid.x), floor(frame / sheet_grid.x));
		paint *= texture(sheet, (clamp(UV, vec2(0.002), vec2(0.998)) + slot) / sheet_grid);
	}
	vec3 normal = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	float lightness = clamp(dot(normal, normalize(vec3(-0.5, 0.75, 0.85))) * 0.5 + 0.5, 0.0, 1.0);
	float cell_light = 0.29 + 0.71 * floor(lightness * bands) / max(1.0, bands - 1.0);
	float edge = pow(1.0 - clamp(abs(dot(normal, VIEW)), 0.0, 1.0), 2.0);
	vec3 tint = paint.rgb;
	if (look == 0 && !textured) {
		tint *= min(cell_light, 1.0);
	}
	if (look == 2) {
		tint = mix(vec3(0.025), tint, edge * 0.65);
	}
	ALBEDO = tint + paint.rgb * (rim * edge + surface_clock.x);
	float noise = value_noise(sculpt_position * noise_scale + vec3(0.0, -surface_clock.y * 2.0, 0.0));
	float erode = mix(1.0, smoothstep(erosion - 0.06, erosion + 0.06, noise), min(erosion * 6.0, 1.0));
	ALPHA = paint.a * erode;
}
