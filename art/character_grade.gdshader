shader_type canvas_item;
uniform float light_side = 0.0;
varying vec4 grade;
varying vec2 local;

void vertex() {
	grade = COLOR;
	local = VERTEX;
}

void fragment() {
	// The heads share a large atlas. Retain eye detail on a small screen
	// while still using mipmaps when the camera pulls back.
	bool body = TEXTURE_PIXEL_SIZE.x > 0.002;
	vec4 paint = texture(TEXTURE, UV, body ? 0.0 : -0.6);
	if (body) {
		vec2 d = TEXTURE_PIXEL_SIZE * 0.56;
		vec4 around = 0.25 * (texture(TEXTURE, UV + d) + texture(TEXTURE, UV - d)
			+ texture(TEXTURE, UV + vec2(d.x, -d.y)) + texture(TEXTURE, UV + vec2(-d.x, d.y)));
		paint.rgb = mix(paint.rgb, around.rgb, 0.42 * smoothstep(0.75, 1.0, around.a));
	}
	float luminance = dot(paint.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 cloth = mix(vec3(luminance), paint.rgb, 0.86);
	float side = clamp(local.x / 45.0, -1.0, 1.0) * light_side;
	float upper = smoothstep(5.0, 155.0, -local.y);
	float value = mix(0.78, 1.03, upper) * (1.0 + 0.19 * side);
	vec3 tone = max(vec3(0.0), cloth * 1.06 - 0.026) * grade.rgb * value;
	// A little of the room's cool bounce remains even in the folds.
	COLOR = vec4(tone + vec3(0.033, 0.038, 0.048), paint.a * grade.a);
}
