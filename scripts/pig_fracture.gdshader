shader_type spatial;
render_mode depth_draw_never, specular_disabled;

uniform vec3 center;
uniform vec3 half_size;
uniform vec2 impact;
uniform float damage;
uniform float pattern;
varying vec3 shell;

void vertex() {
	shell = (VERTEX - center) / half_size;
}

vec3 jitter(vec3 cell) {
	vec3 p = fract(cell * vec3(.1031,.1030,.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// Intersect a fractured volume with the original mesh, including the flanks.
float seam(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	float first = 10.0;
	float second = 10.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 n = vec3(float(x),float(y),float(z));
				vec3 v = n + .15 + .7 * jitter(cell+n) - f;
				float d = dot(v,v);
				second = min(second,max(first,d));
				first = min(first,d);
			}
		}
	}
	return sqrt(second)-sqrt(first);
}

void fragment() {
	vec3 p = shell;
	vec2 delta = p.xz - impact;
	float r = length(vec3(delta, (p.y-.65)*.72));
	float reach = .85 + damage * 2.4;
	vec3 q = p + .037*sin(p.zxy*16.0+pattern) + .012*sin(p.yzx*43.0);
	// Larger fracture cells, with distance rescaled to preserve line width.
	float gap = seam(q*1.20+pattern) * .52;
	// Tapered radial fissures at the first impact.
	float a = atan(delta.y,delta.x+.00001) + pattern;
	float spoke = abs(sin(1.5*a + .23*sin(21.0*r) + .11*sin(41.0*r))) * length(delta) * .67;
	float dist = min(gap,max(spoke,(r-.49)*.45));
	float width = (.007 + .006*damage) * (1.0-.18*smoothstep(.2,reach,r));
	float aa = clamp(fwidth(dist)*.62,.004,.023);
	float edge = 1.0-smoothstep(width+.006-aa,width+.006+aa,dist);
	float core = 1.0-smoothstep(width-aa,width+aa,dist);
	// Fine glaze cracks wrap the whole shell; the impact area develops first.
	float spread = smoothstep(.05,.60,damage);
	float fade = mix(.32 + .68*spread, 1.0, 1.0-smoothstep(reach-.45,reach,r));
	ALBEDO = mix(vec3(.82,.68,.51),vec3(.24,.145,.105),core);
	ROUGHNESS = .78;
	ALPHA = edge * fade * (.44 + .20*damage);
}
