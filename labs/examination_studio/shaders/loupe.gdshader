shader_type canvas_item;
// A round magnifier: draws the part `src` (normalized rect of the face as it stands,
// turned `quarter` times clockwise) into a circle, sampled without mipmaps so what it
// shows is the image's real resolution.
uniform vec4 src = vec4(0.0, 0.0, 1.0, 1.0);
uniform int quarter = 0;
uniform vec4 rim : source_color = vec4(0.95, 0.9, 0.75, 1.0);
uniform vec4 beyond : source_color = vec4(0.1, 0.1, 0.1, 1.0);
uniform sampler2D image : filter_linear;

vec2 to_texture(vec2 v) {
	if (quarter == 1) return vec2(v.y, 1.0 - v.x);
	if (quarter == 2) return vec2(1.0 - v.x, 1.0 - v.y);
	if (quarter == 3) return vec2(1.0 - v.y, v.x);
	return v;
}

void fragment() {
	vec2 v = src.xy + UV * src.zw;
	float d = distance(UV, vec2(0.5));
	vec4 c = beyond;
	if (v.x >= 0.0 && v.y >= 0.0 && v.x <= 1.0 && v.y <= 1.0) {
		vec4 s = texture(image, to_texture(v));
		c = vec4(mix(beyond.rgb, s.rgb, s.a), 1.0);
	}
	float edge = 1.0 - smoothstep(0.49, 0.5, d);
	float ring = smoothstep(0.465, 0.475, d) * edge;
	COLOR = vec4(mix(c.rgb, rim.rgb, ring), edge);
}
