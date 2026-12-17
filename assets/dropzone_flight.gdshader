shader_type spatial;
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
 vec3 field=mix(vec3(0.13,0.33,0.16),vec3(0.40,0.47,0.19),h);
 float rows=sin((p.x+p.y*0.25)*1.9)*0.025;
 float road=1.0-smoothstep(0.038,0.071,min(min(f.x,1.0-f.x),min(f.y,1.0-f.y)));
 float river=1.0-smoothstep(4.5,7.5,abs(p.x+105.0+24.0*sin(p.y*0.017)));
 float patch=1.0-smoothstep(17.0,20.0,distance(p,landing));
 ALBEDO=mix(field+vec3(rows),vec3(0.36,0.35,0.29),road);
 ALBEDO=mix(ALBEDO,vec3(0.08,0.29,0.39),river);
 ALBEDO=mix(ALBEDO,vec3(0.20,0.46,0.18),patch);
 ROUGHNESS=0.95;
}
