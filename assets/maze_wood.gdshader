shader_type spatial;
uniform float detail_quality = 0.0;
uniform vec4 wood_light:source_color=vec4(0.76,0.55,0.36,1.0);
uniform vec4 wood_dark:source_color=vec4(0.45,0.23,0.10,1.0);
uniform float grain_scale=1.0;
uniform float polish=0.58;
varying vec3 wp;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise2(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.0-2.0*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);}
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
	vec2 p=vec2(wp.x+wp.y*0.65,wp.z)*grain_scale;
	float warp=noise2(p*vec2(1.6,0.38))*4.1+noise2(p*vec2(3.0,0.8))*1.6;
	float fibers=sin(p.x*55.0+warp*2.3)*0.5+0.5;
	float broad=sin(p.x*12.0+warp*1.9)*0.5+0.5;
	float detail=noise2(p*vec2(45.0,5.5));
	// Slow cathedral-grain figure: concentric ribbons of darker heartwood.
	float figure=sin(p.x*3.6+warp*0.85+sin(p.y*1.3+warp)*1.1)*0.5+0.5;
	float g=clamp(0.24+0.22*broad+0.18*fibers+0.20*detail+0.12*figure,0.0,1.0);
	vec3 col=mix(wood_dark.rgb,wood_light.rgb,g);
	// Warm amber heartwood and cool dark streaks highlight the satin varnish.
	col=mix(col,wood_light.rgb*vec3(1.08,0.94,0.72),smoothstep(0.62,0.92,figure)*0.25);
	col*=mix(0.86,1.04,smoothstep(0.25,0.7,broad));
	if(detail_quality>0.0){
		float pore=noise2(p*vec2(76.0,13.0));
		float lacquer=pow(1.0-max(0.0,dot(normalize(NORMAL),normalize(VIEW))),3.0);
		float satin=pow(max(0.0,dot(normalize(NORMAL),normalize(vec3(0.35,0.85,0.4)))),8.0);
		col+=detail_quality*(vec3((pore-0.5)*0.05)+vec3(0.075,0.042,0.014)*lacquer+vec3(0.06,0.045,0.02)*satin);
	}
	ALBEDO=col;
	ROUGHNESS=clamp(polish+0.12*(detail-0.5),0.20,0.88);
	SPECULAR=0.55;
	METALLIC=0.04;
}
