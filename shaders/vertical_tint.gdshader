shader_type canvas_item;
// Top-to-bottom tint for the gold lettering.
uniform vec3 top : source_color = vec3(1.0, 0.95, 0.66);
uniform vec3 bottom : source_color = vec3(0.93, 0.65, 0.24);
uniform float height = 60.0;
varying float local_y;

void vertex() {
	local_y = VERTEX.y;
}

void fragment() {
	COLOR.rgb *= mix(top, bottom, smoothstep(0.2, 0.8, local_y / height));
}
