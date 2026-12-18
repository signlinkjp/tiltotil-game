shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 wp;
void vertex(){ wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment(){
	vec2 p=wp.xz+vec2(0.0,0.6);
	float edge=length(p*vec2(0.085,0.060));
	vec3 center=vec3(0.09,0.25,0.31);
	vec3 outer=vec3(0.022,0.078,0.115);
	vec3 col=mix(center,outer,smoothstep(0.15,1.25,edge));
	col+=vec3(0.10,0.22,0.26)*exp(-edge*edge*2.2);
	float ring=sin(edge*22.0-1.4)*0.5+0.5;
	col+=vec3(0.05,0.13,0.15)*pow(ring,10.0)*0.35;
	vec2 g=abs(fract(p*0.45)-0.5);
	float dots=smoothstep(0.455,0.5,max(g.x,g.y));
	col+=vec3(0.06,0.12,0.14)*dots*0.3;
	ALBEDO=col;
}
