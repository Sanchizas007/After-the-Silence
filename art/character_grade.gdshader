shader_type canvas_item;
uniform float light_side = 0.0;
varying vec4 grade;
varying vec2 local;

void vertex() {
	grade = COLOR;
	local = VERTEX;
}

void fragment() {
	vec4 paint = texture(TEXTURE, UV);
	// Restore fine strokes at small scale, without a bright alpha outline.
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec4 around = 0.25 * (texture(TEXTURE, UV + vec2(px.x, 0.0)) +
		texture(TEXTURE, UV - vec2(px.x, 0.0)) +
		texture(TEXTURE, UV + vec2(0.0, px.y)) +
		texture(TEXTURE, UV - vec2(0.0, px.y)));
	paint.rgb += 0.55 * (paint.rgb - around.rgb) * smoothstep(0.82, 1.0, around.a);
	float luminance = dot(paint.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 cloth = mix(vec3(luminance), paint.rgb, 0.86);
	float side = clamp(local.x / 45.0, -1.0, 1.0) * light_side;
	float upper = smoothstep(5.0, 155.0, -local.y);
	float value = mix(0.78, 1.03, upper) * (1.0 + 0.19 * side);
	vec3 tone = max(vec3(0.0), cloth * 1.06 - 0.026) * grade.rgb * value;
	// A little of the room's cool bounce remains even in the folds.
	COLOR = vec4(tone + vec3(0.033, 0.038, 0.048), paint.a * grade.a);
}
