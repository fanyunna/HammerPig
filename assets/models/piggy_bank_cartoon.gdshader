shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

float soft_mask(float value, float edge0, float edge1) {
	return smoothstep(edge0, edge1, value);
}

void fragment() {
	vec3 p = local_position;
	vec3 color = vec3(0.78, 0.28, 0.33); // warm, soft rose glaze

	// Creamy inner ears: upper head, both sides, facing the snout.
	float ear_side = soft_mask(abs(p.x), 0.0031, 0.0040);
	float ear_front = 1.0 - soft_mask(abs(p.y + 0.0061), 0.0011, 0.0018);
	float ear_height = soft_mask(p.z, 0.0047, 0.0055);
	float ear_mask = ear_side * ear_front * ear_height;
	color = mix(color, vec3(0.92, 0.40, 0.39), ear_mask * 0.96);

	// Rounded darker-pink snout at the front of the face.
	float snout_front = 1.0 - soft_mask(p.y, -0.0090, -0.0082);
	float snout_width = 1.0 - soft_mask(abs(p.x), 0.0018, 0.0027);
	float snout_height = 1.0 - soft_mask(abs(p.z), 0.0013, 0.0021);
	float snout_mask = snout_front * snout_width * snout_height;
	color = mix(color, vec3(0.84, 0.27, 0.31), snout_mask);

	// Dark, inset nostrils, one on each side of the snout centerline.
	float nostril_a = length(vec2((p.x - 0.00072) / 0.00034, p.z / 0.00043));
	float nostril_b = length(vec2((p.x + 0.00072) / 0.00034, p.z / 0.00043));
	float nostrils = (1.0 - smoothstep(0.72, 1.15, nostril_a)) + (1.0 - smoothstep(0.72, 1.15, nostril_b));
	float nose_surface = 1.0 - soft_mask(p.y, -0.0095, -0.0088);
	color = mix(color, vec3(0.12, 0.025, 0.035), clamp(nostrils, 0.0, 1.0) * nose_surface);

	// Small dark eyes above the snout, with warm blush below them.
	float eye_a = length(vec3((p.x - 0.0021) / 0.00065, (p.y + 0.0078) / 0.00058, (p.z - 0.0022) / 0.00072));
	float eye_b = length(vec3((p.x + 0.0021) / 0.00065, (p.y + 0.0078) / 0.00058, (p.z - 0.0022) / 0.00072));
	float eyes = (1.0 - smoothstep(0.75, 1.2, eye_a)) + (1.0 - smoothstep(0.75, 1.2, eye_b));
	color = mix(color, vec3(0.08, 0.025, 0.02), clamp(eyes, 0.0, 1.0));
	float cheek_a = length(vec3((p.x - 0.0034) / 0.00085, (p.y + 0.0081) / 0.00078, (p.z - 0.0002) / 0.0010));
	float cheek_b = length(vec3((p.x + 0.0034) / 0.00085, (p.y + 0.0081) / 0.00078, (p.z - 0.0002) / 0.0010));
	float cheeks = (1.0 - smoothstep(0.6, 1.35, cheek_a)) + (1.0 - smoothstep(0.6, 1.35, cheek_b));
	color = mix(color, vec3(0.82, 0.22, 0.30), clamp(cheeks, 0.0, 1.0) * 0.48);

	// Soft rose hooves at the lower edge, darker than the body but still toy-like.
	float hoof_mask = 1.0 - soft_mask(p.z, -0.0060, -0.0051);
	color = mix(color, vec3(0.40, 0.10, 0.13), hoof_mask * 0.88);

	// A narrow brown coin slot on the top, leaving the rest of the back pink.
	float slot = (1.0 - soft_mask(abs(p.x), 0.00020, 0.00036))
		* (1.0 - soft_mask(abs(p.y - 0.0014), 0.0020, 0.0028))
		* soft_mask(p.z, 0.0058, 0.0065);
	color = mix(color, vec3(0.14, 0.055, 0.035), slot);

	ALBEDO = color;
	ROUGHNESS = 0.52;
	METALLIC = 0.0;
}
