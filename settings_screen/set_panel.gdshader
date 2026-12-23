shader_type canvas_item;
// Rounded panel with vertical gradient and gold border. With fill >= 0 it also draws a progress fill.
uniform vec2 size = vec2(100.0);
uniform float radius = 12.0;
uniform float radius_b = -1.0;
uniform float border = 0.0;
uniform vec4 top_color : source_color = vec4(0.3, 0.25, 0.5, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.2, 0.16, 0.35, 1.0);
uniform vec4 border_top : source_color = vec4(0.85, 0.66, 0.36, 1.0);
uniform vec4 border_bottom : source_color = vec4(0.66, 0.46, 0.23, 1.0);
uniform float fill = -1.0;
uniform float fill_inset = 2.0;
uniform vec4 fill_top : source_color = vec4(0.33, 0.71, 0.74, 1.0);
uniform vec4 fill_mid : source_color = vec4(0.15, 0.56, 0.66, 1.0);
uniform vec4 fill_bot : source_color = vec4(0.1, 0.4, 0.52, 1.0);

float sdbox(vec2 p, vec2 b, float r0) {
	float r = (p.y > 0.0 && radius_b >= 0.0) ? radius_b : r0;
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
void fragment() {
	vec2 px = UV * size;
	vec2 p = px - size * 0.5;
	float d = sdbox(p, size * 0.5, radius);
	float a = 1.0 - smoothstep(-0.7, 0.3, d);
	vec4 col = mix(top_color, bottom_color, UV.y);
	if (border > 0.0) {
		float inb = smoothstep(-border - 0.7, -border + 0.3, d);
		col = mix(col, mix(border_top, border_bottom, UV.y), inb);
	}
	if (fill >= 0.0) {
		float inset = border + fill_inset;
		vec2 isz = size - vec2(inset * 2.0);
		float ir = max(radius - inset, 1.0);
		float fw = isz.x * clamp(fill, 0.0, 1.0);
		vec2 c = vec2(-isz.x * 0.5 + fw * 0.5, 0.0);
		float fd = sdbox(p - c, vec2(fw * 0.5, isz.y * 0.5), ir);
		float fa = (1.0 - smoothstep(-0.7, 0.3, fd)) * step(1.0, fw);
		float t = clamp((px.y - inset) / isz.y, 0.0, 1.0);
		vec4 fc = t < 0.45 ? mix(fill_top, fill_mid, t / 0.45) : mix(fill_mid, fill_bot, (t - 0.45) / 0.55);
		fc.rgb += 0.10 * (1.0 - smoothstep(0.0, 0.25, t));
		float tip = exp(-pow((px.x - (inset + fw)) / (isz.y * 0.5), 2.0));
		fc.rgb += vec3(0.55) * tip * 0.5;
		col.rgb = mix(col.rgb, fc.rgb, fa);
	}
	COLOR = vec4(col.rgb, col.a * a);
}
