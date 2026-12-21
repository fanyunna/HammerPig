shader_type canvas_item;
// 凹格：金色斜面外环 + 深色内凹格。全部用圆角矩形 SDF 绘制，
// 所以 112 / 150 等任意尺寸都保持锐利的圆角与均匀的环宽。

uniform vec2 rect_size = vec2(112.0, 112.0);
uniform float corner_radius = 10.0;
uniform float ring_width = 5.0;
uniform vec4 ring_high : source_color = vec4(1.0, 0.88, 0.58, 1.0);
uniform vec4 ring_low : source_color = vec4(0.56, 0.36, 0.12, 1.0);
uniform vec4 inner_top : source_color = vec4(0.14, 0.08, 0.04, 1.0);
uniform vec4 inner_bottom : source_color = vec4(0.30, 0.19, 0.10, 1.0);
uniform float seed = 1.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float sd_round(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - (half_size - vec2(r));
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 px = UV * rect_size;
	vec2 half_size = rect_size * 0.5;
	float d_outer = sd_round(px - half_size, half_size, corner_radius);
	float mask = 1.0 - smoothstep(-1.2, 1.2, d_outer);
	if (mask <= 0.002) {
		discard;
	}

	float inner_radius = max(corner_radius - ring_width, 1.0);
	float d_inner = sd_round(px - half_size, half_size - vec2(ring_width), inner_radius);
	float in_inner = 1.0 - smoothstep(-1.0, 1.0, d_inner);

	// 金色斜面：左上亮、右下暗的整体渐变，再叠一道棱线高光
	float g = clamp(UV.x * 0.55 + (1.0 - UV.y) * 0.75, 0.0, 1.0);
	vec3 gold = mix(ring_low.rgb, ring_high.rgb, pow(g, 1.3));
	gold += vec3(0.22) * (1.0 - smoothstep(0.0, 1.6, abs(d_outer + ring_width * 0.45)));

	// 内凹：上暗下亮的竖向渐变 + 底部内壁反光 + 轻微木纹颗粒
	vec3 inner = mix(inner_top.rgb, inner_bottom.rgb, smoothstep(0.0, 1.0, UV.y));
	inner *= 0.82 + 0.22 * smoothstep(0.15, 0.75, UV.y);
	inner += vec3(0.16, 0.11, 0.05) * (1.0 - smoothstep(0.0, 2.0, abs(d_inner + 2.5)));
	float grain = value_noise(vec2(px.x * 0.08, px.y * 0.02 + seed));
	inner *= 0.95 + 0.10 * grain;

	COLOR = vec4(mix(gold, inner, in_inner), mask);
}
