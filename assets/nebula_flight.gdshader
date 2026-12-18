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
	vec3 col=vec3(0.006,0.010,0.030)+cloud*band*n;
	// Deep violet and teal nebula veils for richer colour depth.
	float veil=noise(p*2.3+vec2(4.1,1.7));
	col+=vec3(0.10,0.03,0.15)*band*smoothstep(0.35,0.85,veil)*0.55;
	col+=vec3(0.02,0.10,0.12)*band*smoothstep(0.55,0.95,noise(p*3.1+vec2(8.0,2.0)))*0.5;
	// Warm galactic core glow near the upper centre.
	vec2 core=UV-vec2(0.58,0.30);
	col+=vec3(0.20,0.14,0.06)*exp(-dot(core,core)*14.0)*0.8;
	// Twinkling fine stars with a soft halo on the brightest ones.
	vec2 cell=UV*vec2(270,180);
	float seed=hash(floor(cell));
	float star=step(0.988,seed)*(1.0-smoothstep(0.03,0.21,length(fract(cell)-0.5)));
	float twinkle=0.78+0.22*sin(TIME*(1.2+seed*2.4)+seed*40.0);
	vec3 star_col=mix(vec3(0.80,0.88,1.0),vec3(1.0,0.88,0.70),hash(floor(cell)+vec2(3.7,9.1)));
	col+=star_col*star*twinkle*0.85+vec3(0.05,0.03,0.10)*band;
	if(detail_quality>0.0){
		float filament=pow(noise(p*17.0+vec2(n*2.5,-n)),2.0)*band;
		float dust=noise(p*39.0)*band;
		float fine_star=step(0.9985,hash(floor(UV*vec2(520,340))))*(1.0-smoothstep(0.04,0.24,length(fract(UV*vec2(520,340))-0.5)));
		col+=detail_quality*(vec3(0.12,0.05,0.22)*filament+vec3(0.018,0.040,0.075)*dust+vec3(0.9,0.95,1.0)*fine_star*0.7);
	}
	ALBEDO=col;
}
