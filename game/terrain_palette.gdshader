shader_type canvas_item;

uniform sampler2D biome_texture : filter_linear, repeat_disable;

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	bool water = base.b > base.r * 1.12 && base.g > base.r * 1.08;
	bool bright_bank = min(min(base.r, base.g), base.b) > 0.985;
	if (water || bright_bank) {
		COLOR = base;
	} else {
		vec3 biome = texture(biome_texture, UV).rgb;
		COLOR = vec4(mix(base.rgb, biome, 0.98), base.a);
	}
}
