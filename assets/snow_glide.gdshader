shader_type spatial;
uniform float detail_quality = 0.0;
render_mode cull_disabled;
uniform float progress=0.0;
uniform float phase=0.0;
uniform float reference_y=0.0;
varying vec2 cp;
float center(float d){return 2.5*sin(d*0.019+phase)+0.85*sin(d*0.043);}
float height_at(float x,float d){
	float rel=x-center(d);
	float bank=max(0.0,abs(rel)-3.9);
	float roller=0.26*exp(-pow(sin((d-12.0)*3.141592653589793/36.0)*3.8,2.0));
	return -d*0.205+0.70*sin(d*0.116)+0.21*sin(d*0.39+phase)+0.15*sin(x*0.62+d*0.11)+bank*bank*0.052+roller;
}
void vertex(){
	vec3 wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	float d=progress-wp.z;
	cp=vec2(wp.x,d);
	float dx=(height_at(wp.x+0.06,d)-height_at(wp.x-0.06,d))/0.12;
	float ds=(height_at(wp.x,d+0.06)-height_at(wp.x,d-0.06))/0.12;
	VERTEX.y=height_at(wp.x,d)-reference_y;
	NORMAL=normalize(vec3(-dx,1.0,ds));
}
void fragment(){
	float edge=smoothstep(3.9,5.8,abs(cp.x-center(cp.y)));
	float stripe=0.027*sin((cp.x-center(cp.y))*33.0+0.8*sin(cp.y*.19))*(1.0-edge);
	float grain=sin(cp.x*81.0+cp.y*33.0)*sin(cp.y*61.0-cp.x*22.0)*0.020;
	float bankgrain=sin(cp.y*.31+cp.x*1.75)*sin(cp.x*2.23-cp.y*.14)*0.060*edge;
	vec3 piste=vec3(0.78,0.84,0.90);
	vec3 loose=vec3(0.50,0.64,0.79);
	float sparkle=pow(max(0.0,sin(cp.x*97.0+cp.y*61.0)*sin(cp.x*43.0-cp.y*71.0)),14.0)*(1.0-edge);
	ALBEDO=mix(piste,loose,edge)+vec3(stripe+grain+bankgrain)+vec3(sparkle*0.22);
	if(detail_quality>0.0){
	float drift=sin(cp.x*7.2+sin(cp.y*0.6)*1.1)*sin(cp.y*4.2);
	float crystal=pow(max(0.0,sin(cp.x*43.0+cp.y*26.0)*sin(cp.y*53.0-cp.x*17.0)),22.0);
	ALBEDO+=detail_quality*vec3(drift*0.023+crystal*0.19);
	}
	EMISSION=vec3(0.02,0.03,0.045);
	ROUGHNESS=0.78;
	METALLIC=0.0;
}
