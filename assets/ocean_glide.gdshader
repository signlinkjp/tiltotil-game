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
	float foam=1.0-smoothstep(0.20,0.78+0.19*sin(d*2.7+elapsed*4.5),dist);
	float a=sin(x*7.3+d*1.6-elapsed*3.4+sin(d*0.8)*1.2);
	float b=sin(d*5.6-x*3.7+elapsed*2.9);
	float bands=pow(max(0.0,a*b),10.0);
	float zfoam=(1.0-smoothstep(0.08,0.19,abs(sin(x*2.65+d*0.46+sin(d*0.67)*0.6-elapsed*1.3))))*0.13;
	vec3 deep=vec3(0.012,0.17,0.38);
	vec3 face=vec3(0.03,0.56,0.66);
	vec3 crest_glow=vec3(0.18,0.86,0.82);
	float wall=clamp(surface_height/6.2,0.0,1.0);
	// Translucent turquoise light inside the wave face, brightest just under the crest.
	float inner=clamp(1.0-abs(wall-0.78)*2.6,0.0,1.0);
	float glint=pow(max(0.0,sin(x*1.7+d*0.9-elapsed*2.1)*sin(x*0.6-d*1.4+elapsed*1.6)),18.0);
	float sunpath=pow(max(0.0,sin(x*0.42-d*0.09+elapsed*0.55)*sin(x*1.9+d*0.5-elapsed*1.9)),26.0);
	vec3 col=mix(deep,face,wall*0.86+0.2)+crest_glow*inner*0.16;
	col+=vec3(bands*0.13+zfoam+glint*0.24+sunpath*0.34);
	// Bubble speckles in the foam and on the water film.
	float spark=smoothstep(0.93,0.99,sin(x*13.7+d*8.3-elapsed*5.1)*sin(d*11.0-x*6.4+elapsed*4.3));
	col+=vec3(0.92,0.98,1.0)*spark*(0.10+foam*0.35);
	col=mix(col,vec3(0.92,0.99,1.0),foam*0.94);
	if(detail_quality>0.0){
		float micro=sin(x*17.0+d*9.2-elapsed*4.6)*sin(d*16.0-x*9.0+elapsed*3.1);
		float fresnel=pow(1.0-max(0.0,dot(normalize(NORMAL),normalize(VIEW))),3.0);
		float lacing=pow(max(0.0,sin(x*8.0+d*2.0+sin(d*4.0)*1.3-elapsed*2.5)),14.0);
		float bubbles=pow(max(0.0,sin(x*31.0+d*17.0-elapsed*6.0)*sin(d*27.0-x*19.0+elapsed*5.0)),18.0);
		col+=detail_quality*(vec3(micro*0.018)+vec3(0.09,0.19,0.25)*fresnel+vec3(lacing*foam*0.12)+vec3(0.20,0.26,0.28)*bubbles*(0.3+foam));
	}
	ALBEDO=col;
	EMISSION=vec3(0.012,0.075,0.10)+vec3(glint*0.24)+vec3(sunpath*0.20)+vec3(0.02,0.10,0.10)*inner;
	ROUGHNESS=mix(0.16,0.6,foam);
	METALLIC=0.03;
	NORMAL=normalize(NORMAL+vec3(a*0.022,b*0.013,b*0.028));
}
