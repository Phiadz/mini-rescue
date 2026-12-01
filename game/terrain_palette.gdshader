shader_type canvas_item;

uniform sampler2D biome_texture : filter_linear, repeat_disable;
uniform sampler2D height_texture : filter_linear, repeat_disable;
uniform vec2 height_texel_size = vec2(0.0078125, 0.0138889);

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	bool water = base.b > base.r * 1.12 && base.g > base.r * 1.08;
	bool bright_bank = min(min(base.r, base.g), base.b) > 0.985;
	if (water || bright_bank) {
		COLOR = base;
	} else {
		vec3 biome = texture(biome_texture, UV).rgb;
		float left = texture(height_texture, UV - vec2(height_texel_size.x, 0.0)).r;
		float right = texture(height_texture, UV + vec2(height_texel_size.x, 0.0)).r;
		float up = texture(height_texture, UV - vec2(0.0, height_texel_size.y)).r;
		float down = texture(height_texture, UV + vec2(0.0, height_texel_size.y)).r;
		vec3 normal = normalize(vec3((left - right) * 5.0, (up - down) * 5.0, 1.0));
		vec3 light_dir = normalize(vec3(-0.45, -0.65, 1.0));
		float relief = clamp(1.0 + 0.75 * (dot(normal, light_dir) - light_dir.z), 0.84, 1.14);
		COLOR = vec4(mix(base.rgb, biome, 0.96) * relief, base.a);
	}
}
