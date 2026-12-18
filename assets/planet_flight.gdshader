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
 vec3 a=mix(vec3(0.12,0.22,0.40),vec3(0.26,0.51,0.68),stripe);
 float ice=smoothstep(0.64,0.82,abs(p.y));
 ALBEDO=mix(a,vec3(0.72,0.79,0.83),ice*0.65+smoothstep(0.59,0.74,n)*0.25);
	if(detail_quality>0.0){
	float wisps=sin(p.y*61.0+noise(p*18.0)*4.2)*0.027;
 ALBEDO+=detail_quality*vec3(wisps, wisps*1.25, wisps*1.55);
	}
 ROUGHNESS=0.94;
 EMISSION=ALBEDO*0.07+vec3(0.04,0.09,0.16)*pow(1.0-max(0.0,dot(normalize(NORMAL),normalize(VIEW))),2.5);
}
