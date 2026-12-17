shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,blend_mix;
void fragment(){
 float d=length(UV-vec2(0.5))*2.0;
 ALBEDO=vec3(0.075,0.039,0.025);
 ALPHA=0.40*pow(max(0.0,1.0-d),1.45);
}
