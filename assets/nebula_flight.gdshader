shader_type spatial;
uniform float detail_quality = 0.0;
render_mode unshaded,cull_disabled,depth_draw_never;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise(vec2 p){
 vec2 i=floor(p),f=fract(p);
 f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void fragment(){
 vec2 p=UV*vec2(3.0,2.0);
 float n=noise(p*4.0)*0.60+noise(p*10.0)*0.27+noise(p*25.0)*0.13;
 float band=exp(-pow((p.y-0.84+0.20*sin(p.x*3.0))*2.8,2.0));
 vec3 cloud=mix(vec3(0.035,0.018,0.085),vec3(0.09,0.14,0.24),n);
 vec3 col=vec3(0.008,0.013,0.036)+cloud*band*n;
 vec2 cell=UV*vec2(270,180);
 float star=step(0.988,hash(floor(cell)))*(1.0-smoothstep(0.03,0.21,length(fract(cell)-0.5)));
 ALBEDO=col+vec3(star*0.72)+vec3(0.05,0.03,0.10)*band;
	if(detail_quality>0.0){
	float filament=pow(noise(p*17.0+vec2(n*2.5,-n)),2.0)*band;
 float dust=noise(p*39.0)*band;
 ALBEDO+=detail_quality*(vec3(0.10,0.04,0.18)*filament+vec3(0.015,0.035,0.065)*dust);
	}
}
