shader_type canvas_item;
// La livrea del Boss e i colori delle navicelle aliene: ogni colore di from_colors diventa quello di to_colors con lo stesso
// posto. I disegni hanno pochi colori esatti, quindi basta confrontarli.
uniform int count = 0;
uniform vec4 from_colors[32] : source_color;
uniform vec4 to_colors[32] : source_color;
uniform vec4 haze : source_color = vec4(0.0);   // foschia di ciò che è lontano: colore e quanta
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	for (int i = 0; i < count; i++) {
		if (distance(c.rgb, from_colors[i].rgb) < 0.004) {
			c.rgb = to_colors[i].rgb;
			break;
		}
	}
	c.rgb = mix(c.rgb, haze.rgb, haze.a);
	COLOR = c * tint;
}
