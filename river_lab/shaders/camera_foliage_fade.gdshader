shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform vec4 base_color : source_color = vec4(0.45,0.65,0.30,1.0);
uniform float coverage : hint_range(0.0,1.0) = 1.0;
void fragment(){
    vec2 p=mod(floor(FRAGCOORD.xy),4.0);
    float d=mod(p.x*2.0+p.y*3.0,4.0)*4.0+mod(p.x+p.y*2.0,4.0);
    if(coverage<0.999 && (d+0.5)/16.0>coverage) discard;
    ALBEDO=base_color.rgb;
    ROUGHNESS=0.96;
    SPECULAR=0.25;
}
