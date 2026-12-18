shader_type spatial;
uniform float detail_quality = 0.0;
render_mode cull_disabled;
uniform vec2 landing=vec2(0.0);
uniform float progress=0.0;
varying vec2 cp;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise2(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.0-2.0*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);}
void vertex(){vec3 wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;cp=vec2(wp.x,progress-wp.z);}
void fragment(){
	vec2 p=cp;
	vec2 g=floor(p/28.0);
	vec2 f=fract(p/28.0);
	float h=hash(g);
	// Lush patchwork of fields with alternating crop colours.
	vec3 field=mix(vec3(0.09,0.36,0.15),vec3(0.50,0.57,0.19),h);
	field=mix(field,vec3(0.58,0.48,0.20),step(0.86,hash(g+vec2(5.3,1.7)))*0.55);
	field=mix(field,vec3(0.16,0.42,0.26),step(0.90,hash(g+vec2(2.1,9.4)))*0.5);
	float rows=sin((p.x+p.y*0.25)*1.9)*0.018+sin((p.x*0.4-p.y)*3.1)*0.012;
	float road=1.0-smoothstep(0.038,0.071,min(min(f.x,1.0-f.x),min(f.y,1.0-f.y)));
	float river=1.0-smoothstep(4.5,7.5,abs(p.x+105.0+24.0*sin(p.y*0.017)));
	float river_glint=pow(max(0.0,sin(p.y*1.4+TIME*1.3)*sin(p.y*0.55-p.x*0.4-TIME*0.9)),18.0)*river;
	float patch=1.0-smoothstep(17.0,20.0,distance(p,landing));
	float town=step(0.93,hash(g*1.7+vec2(3.1,7.7)));
	vec3 col=mix(field+vec3(rows),vec3(0.52,0.48,0.38),road);
	col=mix(col,vec3(0.05,0.34,0.52)+vec3(0.12*sin(p.y*2.4+TIME*1.6)+river_glint*0.36),river);
	// Golden sunlit landing clearing with a soft ring.
	float ring=1.0-smoothstep(0.0,0.9,abs(distance(p,landing)-16.0));
	col=mix(col,vec3(0.30,0.60,0.22)+vec3(0.05)+vec3(0.20,0.17,0.05)*ring,patch);
	col=mix(col,vec3(0.68,0.60,0.46),town*step(0.55,hash(g+vec2(9.0,2.0)))*0.4);
	// Soft cloud shadows drifting slowly over the land.
	float shadow=noise2(p*0.013+vec2(TIME*0.035,TIME*0.015));
	col*=0.86+0.20*smoothstep(0.42,0.72,shadow);
	if(detail_quality>0.0){
		float furrow=sin(p.x*0.92+p.y*0.22)*sin(p.y*0.67);
		float border=1.0-smoothstep(0.07,0.13,min(min(f.x,1.0-f.x),min(f.y,1.0-f.y)));
		float speck=step(0.988,hash(floor(p*2.3)))*(1.0-river)*(1.0-road);
		col+=detail_quality*(vec3(furrow*0.028)*(1.0-river)*(1.0-road)+vec3(0.04,0.07,0.02)*border+vec3(0.9,0.86,0.5)*speck*0.5);
	}
	ALBEDO=col;
	EMISSION=vec3(river_glint*0.20)+vec3(0.05,0.045,0.02)*patch*ring;
	ROUGHNESS=0.92;
}
