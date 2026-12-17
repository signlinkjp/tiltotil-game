shader_type spatial;
varying vec3 local_p;
void vertex(){local_p=VERTEX;}
void fragment(){
 vec3 n=normalize(NORMAL);
 vec3 r=reflect(-normalize(VIEW),n);
 float soft=pow(max(0.0,dot(r,normalize(vec3(-0.64,0.55,0.52)))),7.0);
 float strip=pow(max(0.0,dot(r,normalize(vec3(0.74,0.13,0.65)))),22.0);
 float lower=smoothstep(-0.55,0.55,r.y);
 float brushed=sin(local_p.y*260.0+local_p.z*30.0)*0.018;
 float rim=pow(1.0-max(0.0,dot(n,normalize(VIEW))),3.0);
 ALBEDO=vec3(0.42,0.48,0.54)+vec3(brushed);
 METALLIC=0.91;
 ROUGHNESS=0.19;
 SPECULAR=0.78;
 // Small procedural studio highlights supplement sky reflections in mobile
 // Compatibility mode, without reflecting scene textures or extra cameras.
 EMISSION=vec3(0.040,0.055,0.066)+vec3(0.10,0.13,0.16)*lower+vec3(0.73,0.80,0.88)*soft*0.72+vec3(0.88,0.90,0.93)*strip*0.62+vec3(0.10)*rim;
}
