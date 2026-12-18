shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 wp;
void vertex(){ wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
void fragment(){
	vec2 p=wp.xz+vec2(0.0,0.6);
	float edge=length(p*vec2(0.085,0.060));
	vec3 center=vec3(0.085,0.24,0.30);
	vec3 outer=vec3(0.016,0.060,0.095);
	vec3 col=mix(center,outer,smoothstep(0.15,1.25,edge));
	// Soft teal studio glow under the board plus a slim warm brass rim light.
	col+=vec3(0.10,0.22,0.26)*exp(-edge*edge*2.2);
	col+=vec3(0.16,0.12,0.05)*exp(-pow(edge-0.72,2.0)*22.0);
	float ring=sin(edge*22.0-1.4)*0.5+0.5;
	col+=vec3(0.05,0.13,0.15)*pow(ring,10.0)*0.35;
	vec2 g=abs(fract(p*0.45)-0.5);
	float dots=smoothstep(0.455,0.5,max(g.x,g.y));
	col+=vec3(0.07,0.13,0.15)*dots*0.32;
	// Gentle vignette to focus attention on the board.
	float vig=smoothstep(0.55,1.55,edge);
	col*=1.0-0.22*vig;
	ALBEDO=col;
}
