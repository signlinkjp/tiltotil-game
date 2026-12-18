shader_type spatial;
uniform float detail_quality = 0.0;
render_mode cull_disabled;
uniform float progress=0.0;
uniform float phase=0.0;
uniform float reference_y=0.0;
varying vec2 cp;
varying float world_height;
float center(float d){return 6.4*sin(d*0.010+phase)+3.0*sin(d*0.023);}
float height_at(float x,float d){
 float rel=abs(x-center(d));
 float rise=1.0-exp(-max(0.0,rel-11.0)/13.0);
 return 3.1+1.1*sin(d*0.032)+0.9*sin(x*0.12+d*0.017)+rise*(30.0+5.5*sin(d*0.025+rel*0.10)+3.0*cos(d*0.055-rel*0.21));
}
void vertex(){
 vec3 wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
 float d=progress-wp.z;
 cp=vec2(wp.x,d);
 world_height=height_at(wp.x,d);
 VERTEX.y=world_height-reference_y;
 float dx=(height_at(wp.x+0.1,d)-height_at(wp.x-0.1,d))/0.2;
 float ds=(height_at(wp.x,d+0.1)-height_at(wp.x,d-0.1))/0.2;
 NORMAL=normalize(vec3(-dx,1.0,ds));
}
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise2(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.0-2.0*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);}
void fragment(){
 float rel=abs(cp.x-center(cp.y));
 float strata=sin(world_height*1.4+noise2(cp*0.12)*3.5)*0.035;
 float foliage=(noise2(cp*0.35)-0.5)*0.20+(noise2(cp*1.25)-0.5)*0.08;
 float rock=smoothstep(11.0,25.0,rel);
 vec3 grass=mix(vec3(0.10,0.32,0.15),vec3(0.30,0.50,0.18),0.5+foliage*3.0);
 vec3 cliff=vec3(0.46,0.36,0.27)+vec3(strata+foliage*0.4);
 float river=1.0-smoothstep(2.4,3.5,rel);
 float rip=sin(cp.y*2.8+cp.x*3.0-TIME*2.0)*0.025;
 float glint=pow(max(0.0,sin(cp.y*1.6+cp.x*2.4-TIME*1.8)*sin(cp.x*1.3-cp.y*0.8+TIME*1.2)),16.0);
 vec3 water=vec3(0.05,0.34,0.52)+vec3(rip+glint*0.22);
 ALBEDO=mix(mix(grass,cliff,rock),water,river);
	if(detail_quality>0.0){
	float strata_fine=sin(world_height*5.4+noise2(cp*0.55)*3.0)*0.023;
 float moss=(noise2(cp*2.7)-0.5)*0.075;
 ALBEDO+=detail_quality*((vec3(strata_fine)*rock+vec3(moss*0.65,moss,moss*0.40))*(1.0-river));
	}
 EMISSION=vec3(0.012,0.03,0.035)*smoothstep(11.0,25.0,rel)+vec3(glint*0.18)*river;
 ROUGHNESS=mix(0.94,0.24,river);
}
