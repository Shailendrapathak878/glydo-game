shader_type canvas_item;
// vertical gradient on the light letter fill only; outline and shadow stay dark
uniform float height = 80.0;
uniform vec3 top : source_color = vec3(1.0, 0.98, 0.82);
uniform vec3 bottom : source_color = vec3(1.0, 0.80, 0.30);
varying float y;
void vertex() { y = VERTEX.y; }
void fragment() {
	if (COLOR.r > 0.9 && COLOR.g > 0.9) {
		COLOR.rgb = mix(top, bottom, smoothstep(0.35, 0.68, y / height));
	}
}
