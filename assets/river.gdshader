shader_type spatial;
uniform float detail_quality = 0.0;
render_mode cull_disabled;
uniform float t = 0.0;
uniform vec4 shallow : source_color = vec4(0.08,0.46,0.52,1.0);
uniform vec4 deep : source_color = vec4(0.02,0.16,0.29,1.0);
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
	float ripple=pow(max(0.0,sin(wp.z*2.1+sin(wp.x*1.5)*.7-t*2.9+q*.9)),13.0)*0.08;
	float glint=pow(max(0.0,sin(wp.z*4.6+wp.x*2.2-t*3.4)*sin(wp.x*5.4-wp.z*1.9+t*2.6)),22.0);
	// Sun path shimmer running down the centre of the river.
	float depth_tone=0.50+0.24*a*b+0.10*sin(wp.x*0.8+wp.z*0.34-t*0.8);
	vec3 col=mix(deep.rgb,shallow.rgb,depth_tone);
	col=mix(col,vec3(0.16,0.74,0.72),light_band*0.22);
	// White foam flecks drifting with the current and near the banks.
	float fleck=smoothstep(0.94,0.995,sin(wp.x*7.3+wp.z*2.1-t*2.7)*sin(wp.z*5.1-wp.x*1.7+t*2.2));
	float bank=1.0-smoothstep(0.0,4.6,abs(wp.x));
	col+=vec3(0.82,0.96,0.98)*fleck*(0.18+0.22*bank);
	col+=vec3(light_band*0.10+ripple*0.85+glint*0.24);
	if(detail_quality>0.0){
		float micro=sin(wp.x*19.0+wp.z*7.1-t*3.8)*sin(wp.z*14.0-wp.x*5.0+t*2.2);
		float fresnel=pow(1.0-max(0.0,dot(normalize(NORMAL),normalize(VIEW))),3.0);
		float caustic=pow(max(0.0,sin(wp.x*6.3+sin(wp.z*3.1-t*1.6)*1.4+t)*sin(wp.z*5.4-wp.x*2.2-t*1.2)),10.0);
		col+=detail_quality*(vec3(micro*0.018)+vec3(0.10,0.20,0.24)*fresnel+vec3(0.14,0.34,0.34)*caustic);
	}
	ALBEDO=col;
	EMISSION=vec3(0.014,0.080,0.090)+vec3(glint*0.20)+vec3(light_band*0.035,light_band*0.075,light_band*0.075);
	ROUGHNESS=0.24;
	METALLIC=0.04;
	NORMAL=normalize(NORMAL+vec3(.035*b,.0,.035*a));
}
