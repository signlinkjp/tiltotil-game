shader_type spatial;
uniform float detail_quality = 0.0;
render_mode cull_disabled;
uniform float t = 0.0;
uniform vec4 shallow : source_color = vec4(0.10,0.46,0.48,1.0);
uniform vec4 deep : source_color = vec4(0.03,0.20,0.28,1.0);
varying vec3 wp;
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	VERTEX.y+=0.05*sin(wp.z*1.8-t*2.5+wp.x*.7)+0.023*cos(wp.x*3.5+wp.z*.6+t);
}
void fragment(){
	float q=sin(wp.z*1.27-t*1.9+sin(wp.x*1.72)*0.75);
	float a=sin(wp.z*3.0+wp.x*.9-t*4.1+q*.8);
	float b=sin(wp.x*4.4-wp.z*1.4+t*3.0+q*.7);
	float light_band=pow(max(0.0,a*b),8.0);
	float ripple=pow(max(0.0,sin(wp.z*2.1+sin(wp.x*1.5)*.7-t*2.9+q*.9)),13.0)*0.07;
	float glint=pow(max(0.0,sin(wp.z*4.6+wp.x*2.2-t*3.4)*sin(wp.x*5.4-wp.z*1.9+t*2.6)),22.0);
	ALBEDO=mix(deep.rgb,shallow.rgb,0.52+0.26*a*b)+vec3(light_band*.12+ripple+glint*0.22);
	if(detail_quality>0.0){
	float micro=sin(wp.x*19.0+wp.z*7.1-t*3.8)*sin(wp.z*14.0-wp.x*5.0+t*2.2);
	float fresnel=pow(1.0-max(0.0,dot(normalize(NORMAL),normalize(VIEW))),3.0);
	ALBEDO+=detail_quality*(vec3(micro*0.018)+vec3(0.10,0.18,0.22)*fresnel);
	}
	EMISSION=vec3(0.02,0.08,0.09)+vec3(glint*0.30);
	ROUGHNESS=0.32;
	METALLIC=0.02;
	NORMAL=normalize(NORMAL+vec3(.035*b,0.0,.035*a));
}
