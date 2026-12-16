shader_type spatial;
// 도시 전체 공용 셰이더. 색은 정점 색(선형 공간)에서 가져온다.
// 정점 알파 < 1 = 유리/조명 영역: 1 - alpha 만큼 야간에 발광한다.

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform vec3 glow_color : source_color = vec3(1.0, 0.80, 0.50);
uniform float glow_strength = 2.2;

void fragment() {
	float glass = 1.0 - COLOR.a;
	ALBEDO = COLOR.rgb;
	ROUGHNESS = mix(0.88, 0.22, glass);
	SPECULAR = mix(0.25, 0.65, glass);
	EMISSION = glow_color * glass * night_factor * glow_strength;
}
