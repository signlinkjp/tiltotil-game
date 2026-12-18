shader_type spatial;
uniform float detail_quality = 0.0;
varying vec3 loc;
void vertex(){loc=VERTEX;}
float hash(vec3 p){return fract(sin(dot(p,vec3(127.1,311.7,74.7)))*43758.5453);}
float noise(vec3 p){
	vec3 i=floor(p),f=fract(p);f=f*f*(3.0-2.0*f);
	return mix(mix(mix(hash(i),hash(i+vec3(1,0,0)),f.x),mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),f.y),
	 mix(mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x),mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x),f.y),f.z);
}
void fragment(){
	vec3 p=normalize(loc);
	float n=noise(p*4.1)*0.58+noise(p*9.7)*0.29+noise(p*22.0)*0.13;
	float stripe=sin(p.y*32.0+n*5.8)*0.5+0.5;
	// Banded gas-giant blues with creamy cloud belts and warm storm ovals.
	vec3 a=mix(vec3(0.09,0.19,0.40),vec3(0.24,0.52,0.72),stripe);
	a=mix(a,vec3(0.62,0.72,0.82),smoothstep(0.62,0.80,n)*0.35);
	float storm=exp(-dot(vec2(p.x*2.2+0.4,p.y*3.0-0.3),vec2(p.x*2.2+0.4,p.y*3.0-0.3))*2.6);
	a=mix(a,vec3(0.78,0.52,0.36),storm*0.5);
	float ice=smoothstep(0.64,0.82,abs(p.y));
	a=mix(a,vec3(0.80,0.86,0.90),ice*0.72+smoothstep(0.59,0.74,n)*0.24);
	if(detail_quality>0.0){
		float wisps=sin(p.y*61.0+noise(p*18.0)*4.2)*0.03;
		float swirl=noise(p*13.0+vec3(n*2.0))*0.05;
		a+=detail_quality*(vec3(wisps)+vec3(swirl*1.25,swirl*1.32,swirl*1.45));
	}
	ALBEDO=a;
	ROUGHNESS=0.94;
	float fres=pow(1.0-max(0.0,dot(normalize(NORMAL),normalize(VIEW))),2.5);
	EMISSION=ALBEDO*0.08+vec3(0.05,0.12,0.22)*fres;
}
