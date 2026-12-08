shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec4 shallow_color:source_color=vec4(0.34,0.73,0.65,1.0);
uniform vec4 mid_color:source_color=vec4(0.14,0.55,0.57,1.0);
uniform vec4 deep_color:source_color=vec4(0.055,0.32,0.43,1.0);
uniform vec4 foam_color:source_color=vec4(0.86,0.96,0.86,1.0);
varying vec2 world_xz;
varying float signed_depth;
float hash21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise2(vec2 p){
	vec2 i=floor(p), f=fract(p);f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1.0,0.0)),f.x),mix(hash21(i+vec2(0.0,1.0)),hash21(i+vec2(1.0,1.0)),f.x),f.y);
}
void vertex(){
	world_xz=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
	signed_depth=UV2.x;
}
void fragment(){
	float depth=signed_depth;
	if(depth<=0.006){discard;}
	vec2 p=world_xz;
	float stream=TIME*0.62;
	vec2 q=vec2(p.x*1.45,p.y*0.46+stream);
	float warp=noise2(q*0.72)*1.7+0.25*sin(q.y*1.6);
	float wash=noise2(vec2(q.x+warp,q.y))*0.65+noise2(q*1.9)*0.35;
	vec3 base=mix(shallow_color.rgb,mid_color.rgb,smoothstep(0.02,0.95,depth));
	base=mix(base,deep_color.rgb,smoothstep(0.9,2.5,depth));
	base*=0.90+0.20*wash;
	// Soft, elongated brush marks, warped and broken rather than tiled triangles.
	float ribbon=abs(sin(q.x*3.3+q.y*0.65+warp*1.4));
	float brush=(1.0-smoothstep(0.035,0.16,ribbon))*smoothstep(0.43,0.74,noise2(vec2(q.x*0.9,q.y*2.4)));
	float broad=pow(max(0.0,sin(q.x*2.7+q.y*0.77+warp)),9.0)*smoothstep(0.4,0.8,wash);
	base=mix(base,foam_color.rgb,brush*0.30+broad*0.11);
	float contour=abs(depth-(0.105+0.045*sin(p.y*2.7-TIME*1.2)+0.035*noise2(p*2.3)));
	float edge=(1.0-smoothstep(0.025,0.075,contour))*mix(0.52,1.0,noise2(vec2(p.x*1.6,p.y*2.3+stream)));
	float edge_glow=(1.0-smoothstep(0.03,0.23,depth))*0.12;
	ALBEDO=mix(base,foam_color.rgb,clamp(edge*0.83+edge_glow,0.0,0.9));
	ALPHA=mix(0.47,0.985,smoothstep(0.025,1.65,depth));
	ALPHA=max(ALPHA,edge*0.82);
}
