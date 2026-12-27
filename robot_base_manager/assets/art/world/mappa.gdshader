shader_type canvas_item;
// La mappa del mondo: il disegno delle terre e del mare con sopra le regioni (tinte secondo il
// Panico, confini, quella scelta), le onde, la notte che gira con le luci delle città, le nuvole.
// Ogni pixel d'arte è calcolato intero e resta netto a qualsiasi ingrandimento.

uniform sampler2D ground : filter_nearest, repeat_disable;
uniform sampler2D regions : filter_nearest, repeat_disable;   // R regione, G segni, B distanza dalla costa
uniform sampler2D clouds : filter_nearest, repeat_disable;
uniform vec4 tints[16];          // per regione: colore e forza (0 = com'è disegnata)
uniform int withdrawn = 0;       // un bit per regione ritirata
uniform int hovered = 0;
uniform int selected = 0;
uniform vec4 select_color = vec4(1.0, 0.85, 0.3, 1.0);
uniform float clock = 0.0;
uniform float sun = 0.0;         // longitudine del mezzogiorno, in gradi
uniform float lon0 = -170.0;
uniform float top = 1.6;         // ordinata di Miller del bordo in alto
uniform float night_force = 0.62;

const int BORDER = 1;
const int EDGE = 2;
const int LIGHTS = 4;

float bayer(ivec2 c) {
	int x = c.x & 3;
	int y = c.y & 3;
	int k = x ^ y;
	return (float(((k & 1) << 3) | ((y & 1) << 2) | (k & 2) | ((y & 2) >> 1)) + 0.5) / 16.0;
}

float hash(ivec2 p) {
	return fract(sin(dot(vec2(p), vec2(12.9898, 78.233))) * 43758.5453);
}

float latitude(float row, ivec2 size) {
	return 1.25 * atan(sinh(0.8 * (top - row * TAU / float(size.x))));
}

vec3 cell(ivec2 c, ivec2 size) {
	c = clamp(c, ivec2(0), size - 1);
	vec3 color = texelFetch(ground, c, 0).rgb;
	vec3 data = texelFetch(regions, c, 0).rgb * 255.0 + 0.5;
	int id = int(data.r);
	int marks = int(data.g);
	float shore = floor(data.b) / 16.0;
	float lat = latitude(float(c.y) + 0.5, size);
	float lon = radians(lon0 + (float(c.x) + 0.5) * 360.0 / float(size.x));
	bool gone = id > 0 && ((withdrawn >> id) & 1) == 1;
	if (id == 0) {
		// risacca: l'orlo chiaro si allarga e si stringe
		float wave = sin(clock * 1.3 + float(c.x) * 0.21 + float(c.y) * 0.33);
		if (shore > 1.6 && shore < 3.0 && wave > 0.55) {
			color = mix(color, vec3(0.62, 0.88, 0.86), 0.35);
		}
		// luccichii sul mare aperto
		ivec2 patch_ = ivec2(c.x / 14, c.y / 6);
		float seed = hash(patch_);
		float phase = fract(clock * 0.16 + seed);
		int gx = int(seed * 10.0) + int(phase * 4.0);
		int gy = int(fract(seed * 7.3) * 5.0);
		int lx = c.x - patch_.x * 14;
		if (shore > 3.5 && seed > 0.45 && phase < 0.55 && c.y - patch_.y * 6 == gy && lx >= gx && lx < gx + 3) {
			color = mix(color, vec3(0.45, 0.74, 0.86), 0.5 * sin(phase / 0.55 * PI));
		}
		// meridiani e paralleli ogni 30 gradi, a puntini
		float lat2 = latitude(float(c.y) + 1.5, size);
		float step_ = radians(30.0);
		bool parallel = floor(lat / step_) != floor(lat2 / step_) && (c.x % 4) < 2;
		float lon2 = lon + TAU / float(size.x);
		bool meridian = floor(lon / step_) != floor(lon2 / step_) && (c.y % 4) < 2;
		if (parallel || meridian) {
			color += 0.07;
		}
	} else {
		float light = dot(color, vec3(0.30, 0.55, 0.15));
		vec4 tint = tints[id];
		color = mix(color, tint.rgb * (0.22 + light * 0.98), tint.a);
		if (gone && (c.x + c.y) % 5 < 2) {
			color *= 0.62;
		}
		if ((marks & BORDER) != 0) {
			color = mix(color, vec3(0.05, 0.08, 0.12), 0.62);
		}
		if (id == hovered || id == selected) {
			color = color * 1.10 + 0.03;
		}
	}
	// la notte: gradini retinati, e le città si accendono
	float day = sin(lat) * 0.16 + cos(lat) * 0.987 * cos(lon - radians(sun));
	float dark = clamp((0.06 - day) / 0.30, 0.0, 1.0);
	dark = clamp(floor(dark * 4.0 + bayer(c)) / 4.0, 0.0, 1.0) * night_force;
	color = mix(color, color * vec3(0.30, 0.38, 0.60) + vec3(0.0, 0.012, 0.045), dark);
	if ((marks & LIGHTS) != 0 && dark > 0.35 && !gone) {
		float flicker = 0.75 + 0.25 * step(0.25, fract(hash(c) + clock * 0.35));
		color = mix(vec3(1.0, 0.84, 0.46), vec3(1.0, 0.48, 0.20), clamp(tints[id].a * 1.4, 0.0, 1.0)) * flicker;
	}
	// le nuvole, con la loro ombra
	int drift = int(clock * 1.4);
	ivec2 sky = ivec2((c.x + size.x * 64 - drift) % size.x, c.y);
	int puff = int(texelFetch(clouds, sky, 0).r * 255.0 / 80.0 + 0.5);
	if (puff > 0) {
		vec3 white = puff == 3 ? vec3(1.0, 0.98, 0.94) : puff == 2 ? vec3(0.80, 0.86, 0.92) : vec3(0.56, 0.65, 0.78);
		color = mix(color, white * mix(1.0, 0.30, dark), 0.62);
	} else if (texelFetch(clouds, ivec2((sky.x + size.x - 3) % size.x, max(c.y - 4, 0)), 0).r > 0.1) {
		color *= 0.74;
	}
	// la regione scelta: orlo che pulsa
	if (id > 0 && id == selected && (marks & EDGE) != 0) {
		color = mix(color, select_color.rgb, 0.70 + 0.30 * sin(clock * 5.0));
	}
	return color;
}

void fragment() {
	ivec2 size = textureSize(ground, 0);
	vec2 p = UV * vec2(size);
	vec2 seam = floor(p + 0.5);
	vec2 mixing = clamp((p - seam) / max(fwidth(p), vec2(0.0001)), -0.5, 0.5) + 0.5;
	ivec2 c = ivec2(seam);
	vec3 a = mixing.x < 1.0 ? cell(c + ivec2(-1, mixing.y < 0.5 ? -1 : 0), size) : vec3(0.0);
	vec3 b = mixing.x > 0.0 ? cell(c + ivec2(0, mixing.y < 0.5 ? -1 : 0), size) : vec3(0.0);
	vec3 row = mixing.x <= 0.0 ? a : (mixing.x >= 1.0 ? b : mix(a, b, mixing.x));
	if (mixing.y > 0.0 && mixing.y < 1.0) {
		int other = mixing.y < 0.5 ? 0 : -1;
		vec3 a2 = mixing.x < 1.0 ? cell(c + ivec2(-1, other), size) : vec3(0.0);
		vec3 b2 = mixing.x > 0.0 ? cell(c + ivec2(0, other), size) : vec3(0.0);
		vec3 row2 = mixing.x <= 0.0 ? a2 : (mixing.x >= 1.0 ? b2 : mix(a2, b2, mixing.x));
		row = mix(row, row2, mixing.y < 0.5 ? mixing.y : 1.0 - mixing.y);
	}
	COLOR = vec4(row, 1.0);
}
