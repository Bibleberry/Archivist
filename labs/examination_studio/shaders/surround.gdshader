shader_type canvas_item;
// The presentation surround behind an object: never drawn over the evidence.
// style 0: plain gradient; 1: woven baize (period desk); 2: light table.
uniform vec4 top_color : source_color = vec4(0.47, 0.47, 0.48, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.37, 0.37, 0.38, 1.0);
uniform int style = 0;
uniform float vignette = 0.15;
// Where the lamp stands, in 0..1 of the surround.
uniform vec2 lamp = vec2(0.5, 0.4);
uniform vec2 pixel_size = vec2(1280.0, 800.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec3 c = mix(top_color.rgb, bottom_color.rgb, UV.y);
	vec2 px = UV * pixel_size;
	if (style == 1) {
		float weave = sin(px.x * 1.7) * sin(px.y * 1.7) * 0.012;
		float fibre = (hash(floor(px * 0.5)) - 0.5) * 0.035;
		c += vec3(weave + fibre);
	} else if (style == 2) {
		float grain = (hash(floor(px)) - 0.5) * 0.008;
		c += vec3(grain);
	}
	vec2 aspect = vec2(pixel_size.x / max(pixel_size.y, 1.0), 1.0);
	float d = length((UV - lamp) * aspect);
	c *= 1.0 - vignette * smoothstep(0.15, 1.1, d);
	COLOR = vec4(c, 1.0);
}
