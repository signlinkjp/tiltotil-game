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
	float strata=sin(world_height*1.4+noise2(cp*0.12)*3.5)*0.045;
	float foliage=(noise2(cp*0.35)-0.5)*0.22+(noise2(cp*1.25)-0.5)*0.08;
	float rock=smoothstep(11.0,25.0,rel);
	// Sunlit meadow blend of fresh and deep greens.
	vec3 grass=mix(vec3(0.08,0.31,0.14),vec3(0.34,0.55,0.19),0.5+foliage*3.0);
	// Layered canyon sandstone: ochre, sienna and warm highlights by height.
	float band=sin(world_height*0.55+noise2(cp*0.07)*2.2)*0.5+0.5;
	vec3 cliff=mix(vec3(0.42,0.28,0.19),vec3(0.64,0.47,0.31),band)+vec3(strata+foliage*0.35);
	float sunlit=smoothstep(11.0,30.0,rel)*smoothstep(-2.0,26.0,world_height);
	cliff+=vec3(0.10,0.07,0.03)*sunlit;
	float river=1.0-smoothstep(2.4,3.5,rel);
	float bank=1.0-smoothstep(3.0,5.2,rel);
	// Turquoise river with drifting ripples and bright sun glints.
	float rip=sin(cp.y*2.8+cp.x*3.0-TIME*2.0)*0.032;
	float glint=pow(max(0.0,sin(cp.y*1.6+cp.x*2.4-TIME*1.8)*sin(cp.x*1.3-cp.y*0.8+TIME*1.2)),16.0);
	float sparkle=pow(max(0.0,sin(cp.y*5.1+cp.x*4.3-TIME*3.1)*sin(cp.x*3.7-cp.y*2.9+TIME*2.3)),24.0);
	vec3 water=mix(vec3(0.03,0.28,0.46),vec3(0.10,0.56,0.58),0.5+0.4*rip*8.0)+vec3(rip+glint*0.30+sparkle*0.34);
	float mist=exp(-rel*rel*0.09)*0.10;
	vec3 col=mix(mix(grass,cliff,rock),water,river);
	col=mix(col,vec3(0.72,0.62,0.44),bank*(1.0-river)*0.55);
	col+=vec3(0.85,0.95,1.0)*mist;
	if(detail_quality>0.0){
		float strata_fine=sin(world_height*5.4+noise2(cp*0.55)*3.0)*0.026;
		float moss=(noise2(cp*2.7)-0.5)*0.08;
		float flowers=step(0.985,hash(floor(cp*4.3)))*(1.0-rock)*(1.0-river);
		col+=detail_quality*((vec3(strata_fine)*rock+vec3(moss*0.65,moss,moss*0.40))*(1.0-river));
		col+=detail_quality*vec3(0.95,0.82,0.42)*flowers*0.35;
	}
	ALBEDO=col;
	EMISSION=vec3(0.015,0.038,0.042)*smoothstep(11.0,25.0,rel)+vec3(glint*0.24+sparkle*0.18)*river+vec3(0.03,0.05,0.05)*mist;
	ROUGHNESS=mix(0.92,0.18,river);
	SPECULAR=0.6;
}
