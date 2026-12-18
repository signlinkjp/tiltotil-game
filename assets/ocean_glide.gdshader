shader_type spatial;
uniform float detail_quality = 0.0;
render_mode cull_disabled;
uniform float progress=0.0;
uniform float elapsed=0.0;
uniform float phase=0.0;
uniform float reference_y=0.0;
varying vec2 cp;
varying float surface_height;
float crest(float d,float t){
	return -4.65+0.60*sin(d*0.075-t*1.1+phase)+0.25*cos(d*0.19+t*0.75);
}
float amplitude(float d,float t){
	return 6.25+0.70*sin(d*0.043-t*0.63+phase)+0.32*cos(d*0.11+t*0.35);
}
float height_at(float x,float d,float t){
	float q=(x-crest(d,t))/2.75;
	return 0.12+amplitude(d,t)*exp(-q*q)+0.16*sin(d*0.32-t*2.3+x*0.65)+0.07*cos(x*1.42+d*0.17+t*1.1);
}
void vertex(){
	vec3 wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	float d=progress-wp.z;
	cp=vec2(wp.x,d);
	float h=height_at(wp.x,d,elapsed);
	surface_height=h;
	float dx=(height_at(wp.x+0.06,d,elapsed)-height_at(wp.x-0.06,d,elapsed))/0.12;
	float ds=(height_at(wp.x,d+0.06,elapsed)-height_at(wp.x,d-0.06,elapsed))/0.12;
	VERTEX.y=h-reference_y;
	NORMAL=normalize(vec3(-dx,1.0,ds));
}
void fragment(){
	float x=cp.x;
	float d=cp.y;
	float dist=abs(x-crest(d,elapsed));
	float foam=1.0-smoothstep(0.20,0.75+0.19*sin(d*2.7+elapsed*4.5),dist);
	float a=sin(x*7.3+d*1.6-elapsed*3.4+sin(d*0.8)*1.2);
	float b=sin(d*5.6-x*3.7+elapsed*2.9);
	float bands=pow(max(0.0,a*b),10.0);
	float zfoam=(1.0-smoothstep(0.08,0.19,abs(sin(x*2.65+d*0.46+sin(d*0.67)*0.6-elapsed*1.3))))*0.13;
	vec3 deep=vec3(0.02,0.23,0.42);
	vec3 face=vec3(0.05,0.62,0.66);
	float wall=clamp(surface_height/6.2,0.0,1.0);
	float glint=pow(max(0.0,sin(x*1.7+d*0.9-elapsed*2.1)*sin(x*0.6-d*1.4+elapsed*1.6)),18.0);
	ALBEDO=mix(deep,face,wall*0.84+0.22)+vec3(bands*0.11+zfoam+glint*0.20);
	ALBEDO=mix(ALBEDO,vec3(0.88,0.98,1.0),foam*0.94);
	if(detail_quality>0.0){
	float micro=sin(x*17.0+d*9.2-elapsed*4.6)*sin(d*16.0-x*9.0+elapsed*3.1);
	float fresnel=pow(1.0-max(0.0,dot(normalize(NORMAL),normalize(VIEW))),3.0);
	float lacing=pow(max(0.0,sin(x*8.0+d*2.0+sin(d*4.0)*1.3-elapsed*2.5)),14.0);
	ALBEDO+=detail_quality*(vec3(micro*0.017)+vec3(0.09,0.18,0.23)*fresnel+vec3(lacing*foam*0.11));
	}
	EMISSION=vec3(0.015,0.06,0.08)+vec3(glint*0.22);
	ROUGHNESS=mix(0.22,0.6,foam);
	METALLIC=0.02;
	NORMAL=normalize(NORMAL+vec3(a*0.022,b*0.013,b*0.028));
}
