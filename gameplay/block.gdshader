shader_type canvas_item;
// Glossy block of any cell shape. The shape comes from a small mask texture (1 texel = 1 cell),
// so the same shader draws 1x1 blocks, T shapes and long gate bars.
uniform sampler2D mask : filter_nearest;
uniform ivec2 grid = ivec2(1, 1);
uniform vec2 cell_px = vec2(100.0);
uniform vec2 size_px = vec2(100.0);
uniform float margin = 14.0;
uniform float inset = 4.0;
uniform float radius = 18.0;
uniform vec4 c_top : source_color = vec4(0.95, 0.2, 0.22, 1.0);
uniform vec4 c_bot : source_color = vec4(0.7, 0.06, 0.11, 1.0);
uniform vec4 c_edge : source_color = vec4(0.35, 0.02, 0.06, 1.0);
uniform float glow = 0.0;
uniform float shadow_off = 6.0;
uniform float dim = 0.0;

bool filled(int i, int j) {
	if (i < 0 || j < 0 || i >= grid.x || j >= grid.y) return false;
	return texelFetch(mask, ivec2(i, j), 0).r > 0.5;
}
float sd_block(vec2 p) {
	float d = 1e6;
	for (int j = 0; j < 8; j++) {
		if (j >= grid.y) break;
		for (int i = 0; i < 8; i++) {
			if (i >= grid.x) break;
			if (!filled(i, j)) continue;
			vec2 c = (vec2(float(i), float(j)) + 0.5) * cell_px;
			vec2 h = cell_px * 0.5 - vec2(inset);
			float ext = inset + radius;
			float l = filled(i - 1, j) ? ext : 0.0;
			float r = filled(i + 1, j) ? ext : 0.0;
			float t = filled(i, j - 1) ? ext : 0.0;
			float b = filled(i, j + 1) ? ext : 0.0;
			vec2 lo = c - h - vec2(l, t);
			vec2 hi = c + h + vec2(r, b);
			vec2 cc = (lo + hi) * 0.5;
			vec2 hh = (hi - lo) * 0.5;
			float rr = min(radius, min(hh.x, hh.y));
			vec2 q = abs(p - cc) - hh + rr;
			d = min(d, length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rr);
		}
	}
	return d;
}
void fragment() {
	vec2 p = UV * size_px - vec2(margin);
	float d = sd_block(p);
	float a = 1.0 - smoothstep(-0.7, 0.7, d);
	float ds = sd_block(p - vec2(0.0, shadow_off));
	float sh = (1.0 - smoothstep(-2.0, margin * 0.9, ds)) * 0.5 * (1.0 - a);
	float v = clamp(p.y / (float(grid.y) * cell_px.y), 0.0, 1.0);
	vec3 col = mix(c_top.rgb, c_bot.rgb, v);
	float e = -d;
	vec2 n = vec2(dFdx(d), dFdy(d));
	float nl = length(n);
	n = nl > 0.0001 ? n / nl : vec2(0.0);
	float bev = 1.0 - smoothstep(0.0, inset * 2.4 + 2.0, e);
	float lit = dot(n, normalize(vec2(-0.45, -0.9)));
	col += vec3(0.38) * max(lit, 0.0) * bev;
	col -= vec3(0.28) * max(-lit, 0.0) * bev;
	col = mix(c_edge.rgb, col, smoothstep(0.0, 3.0, e));
	float sheen = (1.0 - smoothstep(0.0, 0.34, (p.y - inset) / cell_px.y)) * smoothstep(0.0, 6.0, e) * 0.17;
	col += vec3(sheen);
	col = mix(col, vec3(0.1, 0.08, 0.12), dim);
	float g = glow * (1.0 - smoothstep(0.0, 18.0, d)) * (1.0 - a);
	float alpha = clamp(a + sh + g * 0.9, 0.0, 1.0);
	vec3 rgb = (col * a + vec3(1.0, 0.92, 0.55) * g * 0.9) / max(alpha, 0.001);
	COLOR = vec4(rgb, alpha);
}
