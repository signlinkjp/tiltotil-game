shader_type spatial;
uniform float detail_quality = 0.0;
render_mode cull_disabled;
uniform vec2 landing=vec2(0.0);
uniform float progress=0.0;
varying vec2 cp;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
void vertex(){vec3 wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;cp=vec2(wp.x,progress-wp.z);}
void fragment(){
 vec2 p=cp;
 vec2 g=floor(p/28.0);
 vec2 f=fract(p/28.0);
 float h=hash(g);
 vec3 field=mix(vec3(0.11,0.37,0.16),vec3(0.48,0.54,0.20),h);
 float rows=sin((p.x+p.y*0.25)*1.9)*0.016;
 float road=1.0-smoothstep(0.038,0.071,min(min(f.x,1.0-f.x),min(f.y,1.0-f.y)));
 float river=1.0-smoothstep(4.5,7.5,abs(p.x+105.0+24.0*sin(p.y*0.017)));
 float patch=1.0-smoothstep(17.0,20.0,distance(p,landing));
 float town=step(0.93,hash(g*1.7+vec2(3.1,7.7)));
 ALBEDO=mix(field+vec3(rows),vec3(0.45,0.42,0.34),road);
 ALBEDO=mix(ALBEDO,vec3(0.07,0.34,0.50)+vec3(0.10*sin(p.y*2.4+TIME*1.6)),river);
 ALBEDO=mix(ALBEDO,vec3(0.24,0.56,0.20)+vec3(0.04),patch);
 ALBEDO=mix(ALBEDO,vec3(0.62,0.57,0.47),town*step(0.55,hash(g+vec2(9.0,2.0)))*0.35);
	if(detail_quality>0.0){
	float furrow=sin(p.x*0.92+p.y*0.22)*sin(p.y*0.67);
 float border=1.0-smoothstep(0.07,0.13,min(min(f.x,1.0-f.x),min(f.y,1.0-f.y)));
 ALBEDO+=detail_quality*(vec3(furrow*0.025)*(1.0-river)*(1.0-road)+vec3(0.035,0.06,0.018)*border);
	}
 ROUGHNESS=0.92;
}
