shader_type canvas_item;
// Optional, off by default: the image is drawn with no material at all unless one of
// these comparisons is switched on, so evidence pixels reach the screen unaltered.
// relief_strength > 0: raking light from an authored relief (height) map.
// wash > 0: an "atmospheric" sepia-and-soften treatment, shown only to compare how
// such a filter costs legibility. Not for evidence.
uniform sampler2D relief : filter_linear_mipmap, hint_default_black;
uniform float relief_strength = 0.0;
uniform vec2 relief_texel = vec2(0.0005, 0.0005);
uniform float light_angle = 2.4;
uniform float light_elevation = 0.35;
uniform float bump = 6.0;
uniform float wash = 0.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (relief_strength > 0.0) {
		float hl = texture(relief, UV - vec2(relief_texel.x, 0.0)).r;
		float hr = texture(relief, UV + vec2(relief_texel.x, 0.0)).r;
		float hu = texture(relief, UV - vec2(0.0, relief_texel.y)).r;
		float hd = texture(relief, UV + vec2(0.0, relief_texel.y)).r;
		vec3 n = normalize(vec3((hl - hr) * bump, (hu - hd) * bump, 1.0));
		vec3 l = normalize(vec3(cos(light_angle) * cos(light_elevation), sin(light_angle) * cos(light_elevation), sin(light_elevation)));
		float lit = 0.25 + 1.2 * max(dot(n, l), 0.0) / max(sin(light_elevation), 0.2);
		c.rgb = mix(c.rgb, c.rgb * lit, relief_strength);
	}
	if (wash > 0.0) {
		vec4 soft = textureLod(TEXTURE, UV, 2.5);
		float lum = dot(soft.rgb, vec3(0.3, 0.59, 0.11));
		vec3 sepia = vec3(lum * 1.05 + 0.06, lum * 0.88 + 0.04, lum * 0.62);
		c.rgb = mix(c.rgb, mix(soft.rgb, sepia, 0.75) * 0.82 + vec3(0.05, 0.03, 0.0), wash);
	}
	COLOR = c;
}
