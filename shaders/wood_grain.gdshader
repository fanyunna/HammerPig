shader_type canvas_item;
// 程序化木纹：横向木板 + 拉伸噪声年轮 + 板缝 + 外框浮雕带 + 四角压暗。
// 我的背包页的木纹底、详情面板底、页面外深色背景都用这一套，只改 uniform。

uniform vec2 rect_size = vec2(1200.0, 610.0);
uniform float corner_radius = 8.0;
uniform vec4 base_color : source_color = vec4(0.34, 0.20, 0.10, 1.0);
uniform vec4 grain_color : source_color = vec4(0.52, 0.34, 0.17, 1.0);
uniform float plank_height = 76.0;
uniform float grain_strength = 0.30;
uniform float frame_band = 26.0; // >0 时在四周绘制画框浮雕带
uniform float vignette = 0.30;
uniform float seed = 2.0;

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

void fragment() {
	vec2 px = UV * rect_size;
	vec2 half_size = rect_size * 0.5;
	// 圆角遮罩：和外层 Panel 的金色描边圆角对齐，避免方形角落露出来
	vec2 q = abs(px - half_size) - (half_size - vec2(corner_radius));
	float dist = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner_radius;
	float mask = 1.0 - smoothstep(-1.5, 1.5, dist);
	if (mask <= 0.002) {
		discard;
	}

	// 每块木板独立的相位 / 频率 / 色相，避免整片看起来像拉丝金属
	float row = floor(px.y / plank_height);
	float f = fract(px.y / plank_height);
	float row_rand = hash12(vec2(row, seed * 7.0));
	float row_rand2 = hash12(vec2(row + 13.0, seed * 3.0));
	float warp = value_noise(vec2(px.x * 0.0035, px.y * 0.02 + seed)) * 2.0 - 1.0;
	float tone = value_noise(vec2(px.x * 0.0014 + row_rand2 * 3.0, px.y * 0.10 + warp * 1.2));
	float streak = value_noise(vec2(px.x * 0.02, px.y * (0.5 + row_rand2 * 0.6) + warp * 4.0));
	float lines = 0.5 + 0.5 * sin((px.y + warp * 8.0 + row_rand * 60.0) * (1.5 + row_rand2 * 1.2));
	lines = pow(lines, 3.0);

	vec3 col = base_color.rgb;
	col = mix(col, grain_color.rgb, 0.10 + 0.34 * row_rand);
	col *= 1.0 - grain_strength * (1.0 - tone) * 0.9;
	col *= 0.90 + 0.20 * streak;
	col *= 1.0 - 0.05 * lines;
	// 低频大色块，打散均匀感
	col *= 0.94 + 0.12 * value_noise(vec2(px.x * 0.0032 + seed, px.y * 0.012));

	// 板缝：交界处一道暗缝，缝下方一道窄高光，木板才立得起来
	float sy = f * plank_height;
	col *= 1.0 - 0.70 * (1.0 - smoothstep(0.0, 1.4, min(sy, plank_height - sy)));
	col += vec3(0.05, 0.034, 0.015) * (1.0 - smoothstep(0.0, 2.5, abs(sy - 3.5)));

	// 外框带：整体提亮，内缘一道亮棱、外缘一道暗槽，做出画框厚度
	float band = min(min(px.x, px.y), min(rect_size.x - px.x, rect_size.y - px.y));
	if (frame_band > 0.5 && band < frame_band) {
		col *= 1.14;
		float ridge = 1.0 - smoothstep(0.0, 2.0, abs(band - frame_band * 0.55));
		float groove = 1.0 - smoothstep(0.0, 2.5, abs(band - frame_band + 1.5));
		col += vec3(0.12, 0.085, 0.04) * ridge;
		col *= 1.0 - 0.30 * groove;
	}

	// 四角轻压暗，只做层次不抢木纹
	vec2 v = (UV - 0.5) * vec2(1.0, 0.85);
	col *= 1.0 - vignette * dot(v, v) * 1.6;

	COLOR = vec4(col, mask);
}
