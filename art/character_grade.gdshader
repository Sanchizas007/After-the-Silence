shader_type canvas_item;

varying vec4 grade;

void vertex() {
	grade = COLOR;
}

void fragment() {
	vec4 pigment = texture(TEXTURE, UV);
	float luminance = dot(pigment.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 muted = mix(vec3(luminance), pigment.rgb, 0.83);
	vec3 toned = 1.14 * muted / (vec3(1.0) + 0.20 * muted);
	COLOR = vec4(toned * grade.rgb, pigment.a * grade.a);
}
