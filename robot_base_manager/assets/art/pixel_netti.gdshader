shader_type canvas_item;
// Pixel art a qualsiasi ingrandimento: ogni pixel d'arte resta un quadrato pieno e solo il
// confine tra due pixel, largo un pixel dello schermo, è sfumato. Serve il filtro LINEAR.

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 uv = UV / TEXTURE_PIXEL_SIZE;
	vec2 seam = floor(uv + 0.5);
	uv = seam + clamp((uv - seam) / max(fwidth(uv), vec2(0.0001)), -0.5, 0.5);
	COLOR = texture(TEXTURE, uv * TEXTURE_PIXEL_SIZE) * tint;
}
