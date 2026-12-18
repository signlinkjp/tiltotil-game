shader_type spatial;
varying vec3 local_p;
void vertex(){local_p=VERTEX;}
void fragment(){
	vec3 n=normalize(NORMAL);
	vec3 view=normalize(VIEW);
	vec3 r=reflect(-view,n);
	// Heavy polished iron ball: broad soft box reflection, tight strip highlight
	// and a warm bounce from the wooden board around the lower rim.
	float soft=pow(max(0.0,dot(r,normalize(vec3(-0.64,0.55,0.52)))),7.0);
	float strip=pow(max(0.0,dot(r,normalize(vec3(0.74,0.13,0.65)))),22.0);
	float strip2=pow(max(0.0,dot(r,normalize(vec3(0.15,0.72,-0.67)))),34.0);
	float lower=smoothstep(-0.55,0.55,r.y);
	float brushed=sin(local_p.y*260.0+local_p.z*30.0)*0.02;
	// Turned lathe rings and a darker equatorial groove give the sphere weight.
	float groove=1.0-smoothstep(0.02,0.06,abs(fract(local_p.y*3.0)-0.5));
	float rim=pow(1.0-max(0.0,dot(n,view)),3.0);
	vec3 base=mix(vec3(0.26,0.31,0.37),vec3(0.50,0.56,0.63),lower)+vec3(brushed*0.6);
	base*=1.0-0.26*groove;
	ALBEDO=base;
	METALLIC=0.94;
	ROUGHNESS=0.17;
	SPECULAR=0.82;
	// Small procedural studio highlights supplement sky reflections in mobile
	// Compatibility mode, without reflecting scene textures or extra cameras.
	EMISSION=vec3(0.028,0.040,0.050)+vec3(0.09,0.12,0.15)*lower
		+vec3(0.78,0.85,0.93)*soft*0.78
		+vec3(0.92,0.94,0.97)*strip*0.68
		+vec3(0.70,0.78,0.86)*strip2*0.45
		+vec3(0.16,0.11,0.06)*smoothstep(0.1,0.9,1.0-r.y)*0.5
		+vec3(0.10)*rim*vec3(0.8,0.9,1.0);
}
