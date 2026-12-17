shader_type canvas_item;
// Palette swap for the goblin skins (GoblinSkins): only the green skin of the goblin is moved to the skin's hue
// (hue_target; the shading keeps its own relative hue) and its saturation and brightness are scaled.

const float SKIN_BASE = 0.25;
const float SKIN_HUE_MIN = 0.17;
const float SKIN_HUE_MAX = 0.40;
const float SKIN_SAT_MIN = 0.30;

uniform float hue_target = -1.0; // 0..1 on the colour wheel; below 0 keeps the hue
uniform float sat_mul = 1.0;
uniform float val_mul = 1.0;

vec3 rgb_to_hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv_to_rgb(vec3 c) {
	vec4 k = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + k.xyz) * 6.0 - k.www);
	return c.z * mix(k.xxx, clamp(p - k.xxx, 0.0, 1.0), c.y);
}

void fragment() {
	vec4 tex = COLOR;   // the sprite's pixel, already multiplied by the node's modulate
	vec3 hsv = rgb_to_hsv(tex.rgb);
	// Only the green skin is dyed: hoods, helmets, crowns, eyes and the rank 16 keep their colour. Brightness has no
	// upper cap so the white flash of flash_damage still works.
	if (hsv.x >= SKIN_HUE_MIN && hsv.x <= SKIN_HUE_MAX && hsv.y >= SKIN_SAT_MIN) {
		if (hue_target >= 0.0) {
			hsv.x = fract(hsv.x + hue_target - SKIN_BASE);
		}
		hsv.y = clamp(hsv.y * sat_mul, 0.0, 1.0);
		hsv.z = max(hsv.z * val_mul, 0.0);
		COLOR = vec4(hsv_to_rgb(hsv), tex.a);
	}
}
