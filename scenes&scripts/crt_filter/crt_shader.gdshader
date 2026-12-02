shader_type canvas_item;
render_mode unshaded, skip_vertex_transform;
uniform sampler2D screen_texture: hint_screen_texture, filter_linear_mipmap;


const float curvature = 12.0;                     
const float horizontal_lines = 480.0;             
uniform float vignette_multiplier: hint_range(0.0, 1.5) = 0.45;
const float bleed = 0.05;                           
const float static = 0.05;                          
const float green_tint = 2.5;                      
const float warm_tint = 1.4;                        



void fragment() {
	vec2 centered_uv = SCREEN_UV * 2.0 - 1.0;
	vec2 uv_offcet = centered_uv.yx / curvature;
	vec2 warped_uv = centered_uv + centered_uv * uv_offcet * uv_offcet;
	vec3 cutoff = vec3(step(abs(warped_uv.x), 1.0) * step(abs(warped_uv.y), 1.0));
	vec3 lines = vec3(sin(2.0 * warped_uv.y * horizontal_lines)* 0.2 + 0.9);
	vec3 vignette = vec3(length(pow(abs(centered_uv), vec2(4.0))/ 3.0));
	vec3 screen_color = textureLod(screen_texture, (warped_uv + 1.0) / 2.0, bleed).rgb * cutoff * lines;
	screen_color -= vignette * vignette_multiplier;
	COLOR = step(0.5, texture(TEXTURE, UV));
	COLOR = vec4(screen_color, 1.0);

	COLOR.rgb += (fract(sin(dot(SCREEN_UV / SCREEN_PIXEL_SIZE + TIME, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * static;


}