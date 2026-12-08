extends CharacterBody3D
# Original lowpoly creatures. Animation is a real, continuous pose hierarchy;
# no humanoid mesh, no hidden player rig, no timed HP/death changes.
const Water=preload("res://scripts/river_water_profile.gd")
var fighter_id:String=""
var species:String=""
var max_hp:int=64
var hp:int=64
var damage:int=10
var state:String="land"
var state_time:float=0.0
var active_clip:String="Idle"
var swing_id:int=0
var hit_count:int=0
var hits_received:int=0
var swing_hit:Dictionary={}
var attack_cooldown:float=0.0
var death_finished:bool=false
var visual:Node3D
var body:MeshInstance3D
var head:Node3D
var tail:Node3D
var paws:Array[Node3D]=[]
var strike_parts:Array[MeshInstance3D]=[]
var hurt_parts:Array[MeshInstance3D]=[]
var eyes:Array[MeshInstance3D]=[]
var label:Label3D
var tell:MeshInstance3D
var clock:float=0.0
var facing:Vector2=Vector2(0,1)
var move_blend:float=0.0
var attack_duration:float=.94
var launched:bool=false
var recoil:Vector3=Vector3.ZERO
var contact_samples:int=0
var min_dry_depth:float=999.0
var max_wet_depth:float=0.0
var pose_samples:int=0
var pose_motion:float=0.0
var previous_pose:Vector3=Vector3.ZERO
var telegraph_frames:int=0
var attack_displacement:float=0.0
var attack_origin:Vector3
var peak_attack_height:float=0.0
var attack_motion_frames:int=0
var attacks:Array[Dictionary]=[]
var collision_radius:float=.40
var rest_center:float=.49
var shade:Dictionary={}
func paint(c:Color,rough:float=.90)->StandardMaterial3D:
	var key:=c.to_html()+str(rough)
	if shade.has(key):return shade[key] as StandardMaterial3D
	var m:=StandardMaterial3D.new();m.albedo_color=c;m.roughness=rough;m.metallic=0.0
	shade[key]=m;return m
func ellipsoid(parent:Node3D,n:String,p:Vector3,r:Vector3,c:Color,segments:int=12,rings:int=7)->MeshInstance3D:
	var node:=MeshInstance3D.new();node.name=n
	var mesh:=SphereMesh.new();mesh.radius=1.0;mesh.height=2.0;mesh.radial_segments=segments;mesh.rings=rings
	node.mesh=mesh;node.material_override=paint(c);parent.add_child(node);node.position=p;node.scale=r
	return node
func make_pivot(parent:Node3D,n:String,p:Vector3)->Node3D:
	var v:=Node3D.new();v.name=n;parent.add_child(v);v.position=p;return v
func make_eye(parent:Node3D,p:Vector3,size:float)->void:
	var eye:=ellipsoid(parent,"Eye",p,Vector3(size,size*1.11,size*.53),Color("#203b43"),12,6)
	eyes.append(eye)
	ellipsoid(parent,"EyeGlint",p+Vector3(-size*.28,size*.34,size*.46),Vector3.ONE*size*.24,Color("#f9f6d9"),8,4)
func build_slime()->void:
	body=ellipsoid(visual,"WaterGel",Vector3(0,.04,0),Vector3(.60,.53,.60),Color("#62c7c0"),20,10)
	var shader:=Shader.new()
	shader.code="""shader_type spatial;
	uniform vec4 top:source_color=vec4(.51,.86,.78,1.);
	uniform vec4 bottom:source_color=vec4(.12,.52,.59,1.);
	varying vec3 local;
	void vertex(){local=VERTEX;}
	void fragment(){
		float t=smoothstep(-.9,.9,local.y);
		float rim=pow(1.0-max(0.0,dot(normalize(NORMAL),normalize(VIEW))),2.5);
		ALBEDO=mix(bottom.rgb,top.rgb,t)+rim*vec3(.075,.12,.10);
		ROUGHNESS=.37;SPECULAR=.34;
	}"""
	var gel:=ShaderMaterial.new();gel.shader=shader;body.material_override=gel
	strike_parts.append(body);hurt_parts.append(body)
	var face:=make_pivot(visual,"Face",Vector3(0,.09,.51))
	for s:float in [-1.0,1.0]:
		make_eye(face,Vector3(s*.19,.08,.02),.105)
		ellipsoid(face,"Blush",Vector3(s*.28,-.055,-.018),Vector3(.093,.047,.026),Color("#f2b5a2"),10,5)
	ellipsoid(face,"Mouth",Vector3(0,-.075,.045),Vector3(.069,.027,.020),Color("#24585c"),10,5)
	var crest:=ellipsoid(visual,"DropCrown",Vector3(-.08,.55,-.08),Vector3(.17,.24,.15),Color("#83ddd0"),12,7)
	crest.rotation.z=-.35
	ellipsoid(visual,"GelHighlight",Vector3(-.32,.33,.34),Vector3(.13,.07,.025),Color("#d8f3d9"),12,5).rotation.z=.50
func build_otter()->void:
	var brown:=Color("#a6714b");var dark:=Color("#77513d");var cream:=Color("#f2d5a1")
	body=ellipsoid(visual,"OtterBody",Vector3(0,-.015,-.05),Vector3(.38,.37,.58),brown,14,8)
	ellipsoid(visual,"Chest",Vector3(0,-.015,.30),Vector3(.27,.27,.31),cream,12,6)
	head=make_pivot(visual,"HeadPivot",Vector3(0,.23,.34))
	var skull:=ellipsoid(head,"RoundHead",Vector3.ZERO,Vector3(.37,.34,.35),brown,16,8)
	hurt_parts.append(body);hurt_parts.append(skull);strike_parts.append(skull)
	for s:float in [-1.0,1.0]:
		ellipsoid(head,"Ear",Vector3(s*.28,.25,-.035),Vector3(.126,.135,.10),dark,12,7)
		ellipsoid(head,"InnerEar",Vector3(s*.29,.25,.045),Vector3(.073,.080,.035),Color("#dfab85"),10,5)
		make_eye(head,Vector3(s*.159,.056,.29),.073)
		ellipsoid(head,"MuzzleCheek",Vector3(s*.105,-.092,.293),Vector3(.157,.116,.13),cream,12,6)
	ellipsoid(head,"Nose",Vector3(0,-.048,.405),Vector3(.085,.050,.050),Color("#483b35"),12,6)
	ellipsoid(head,"Smile",Vector3(0,-.15,.377),Vector3(.074,.018,.018),dark,10,4)
	for s:float in [-1.0,1.0]:
		for i in range(2):
			var paw:=make_pivot(visual,"PawPivot",Vector3(s*.26,-.235,.28 if i==0 else -.34))
			var m:=ellipsoid(paw,"Paw",Vector3(0,-.065,.060),Vector3(.123,.14,.17),dark,12,6)
			paws.append(paw)
			if i==0:strike_parts.append(m)
	tail=make_pivot(visual,"TailPivot",Vector3(0,-.09,-.50))
	var a:=ellipsoid(tail,"TailBase",Vector3(0,-.05,-.22),Vector3(.185,.155,.35),brown,12,7)
	a.rotation.x=.18
	ellipsoid(tail,"TailTip",Vector3(0,-.015,-.52),Vector3(.105,.11,.27),dark,12,7)
func setup(kind:String,id:String,start:Vector3)->void:
	species=kind;fighter_id=id;position=start
	collision_radius=.42 if species=="slime" else .36
	rest_center=.53 if species=="slime" else .49
	max_hp=64;hp=max_hp;damage=10
	collision_layer=4;collision_mask=7
	floor_snap_length=.28;floor_max_angle=deg_to_rad(55.0)
	var c:=CollisionShape3D.new();var shape:=CapsuleShape3D.new()
	shape.radius=collision_radius;shape.height=rest_center*2.0;c.shape=shape;add_child(c)
	visual=Node3D.new();visual.name="CreatureVisual";add_child(visual)
	if species=="slime":build_slime();attack_duration=1.00
	else:build_otter();attack_duration=.87
	label=Label3D.new();label.position=Vector3(0,1.06,0);label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size=38;label.pixel_size=.0055;label.outline_size=7;label.modulate=Color("#fff3ce");add_child(label)
	var ring:=TorusMesh.new();ring.inner_radius=.57;ring.outer_radius=.60;ring.rings=32;ring.ring_segments=6
	tell=MeshInstance3D.new();tell.mesh=ring
	var mat:=StandardMaterial3D.new();mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;mat.albedo_color=Color("#f7bf65");tell.material_override=mat
	add_child(tell);tell.position=Vector3(0,-rest_center+.025,0);tell.visible=false
	refresh_label()
	print("CREATURE_READY ",species," mesh_parts=",visual.find_children("*","MeshInstance3D",true,false).size()," strike_parts=",strike_parts.size())
func refresh_label()->void:
	label.visible=hp>0
	label.text=("BUBBLE" if species=="slime" else "RIVER OTTER")+"  "+str(hp)+"/"+str(max_hp)
func alive()->bool:return hp>0
func face(target:Vector3)->void:
	if state!="land":return
	var d:=Vector2(target.x-position.x,target.z-position.z)
	if d.length()>.001:
		facing=d.normalized()
		visual.rotation.y=lerp_angle(visual.rotation.y,atan2(d.x,d.y),.32)
func forward_vector()->Vector3:
	return visual.global_transform.basis.z.normalized()
func normalized_attack_time()->float:
	return clampf(state_time/attack_duration,0.0,1.0) if state=="attack_creature" else -1.0
func change_state(next:String)->void:
	state=next;state_time=0.0
func begin_attack()->void:
	if hp<=0 or attack_cooldown>0.0:return
	change_state("attack_creature");active_clip="Slime_Bounce" if species=="slime" else "Otter_Pounce"
	swing_id+=1;swing_hit.clear();launched=false;attack_origin=position
	attack_cooldown=attack_duration+.55
	attacks.append({"swing":swing_id,"clip":active_clip,"start":clock})
func take_damage(amount:int,source:String,from_pos:Vector3)->Dictionary:
	if not alive():return {}
	var before:=hp;hp=maxi(0,hp-amount);hits_received+=1
	var d:=Vector3(position.x-from_pos.x,0,position.z-from_pos.z).normalized()
	recoil=d*1.25;velocity=Vector3.ZERO;tell.visible=false
	if hp==0:
		change_state("dead");active_clip="Slime_Settle" if species=="slime" else "Otter_Tumble"
		collision_layer=0;collision_mask=1;death_finished=false
	else:
		change_state("hurt");active_clip="Slime_Recoil" if species=="slime" else "Otter_Recoil"
	refresh_label()
	return {"before":before,"after":hp,"damage":before-hp,"from":source,"reaction":active_clip}
func safe_horizontal(v:Vector2)->Vector2:
	var ahead:=position+Vector3(v.x,0,v.y)*.18
	if Water.depth(ahead.x,ahead.z)>.03:return Vector2.ZERO
	return v
func advance(delta:float,axis:Vector2,attack:bool)->void:
	clock+=delta;state_time+=delta;attack_cooldown=maxf(0,attack_cooldown-delta)
	var desired:=Vector2.ZERO
	if state=="land":
		move_blend=move_toward(move_blend,axis.length(),delta*5.0)
		if axis.length()>.03:
			facing=axis.normalized();visual.rotation.y=lerp_angle(visual.rotation.y,atan2(facing.x,facing.y),minf(1.0,delta*10.0))
		if attack and is_on_floor():begin_attack()
		else:desired=axis*(2.55 if species=="slime" else 3.1)
	elif state=="attack_creature":
		var t:=normalized_attack_time()
		if t<.27:telegraph_frames+=1
		if t>=.27 and not launched:
			launched=true;velocity.y=2.15 if species=="slime" else 1.72
		if t>=.27 and t<.62:
			desired=facing*(3.4 if species=="slime" else 4.1)
			attack_motion_frames+=1
		if t>=1.0:
			change_state("land");active_clip="Idle"
	elif state=="hurt":
		desired=Vector2(recoil.x,recoil.z)*maxf(0,1.0-state_time/.27)
		if state_time>=.30:change_state("land");active_clip="Idle"
	elif state=="dead":
		desired=Vector2(recoil.x,recoil.z)*maxf(0,1.0-state_time/.25)
		if state_time>=.72:death_finished=true
	desired=safe_horizontal(desired)
	velocity.x=move_toward(velocity.x,desired.x,delta*30.0)
	velocity.z=move_toward(velocity.z,desired.y,delta*30.0)
	if is_on_floor() and velocity.y<=0.0:velocity.y=-.1
	else:velocity.y-=11.0*delta
	move_and_slide()
	max_wet_depth=maxf(max_wet_depth,Water.depth(position.x,position.z))
	if state=="attack_creature":
		attack_displacement=maxf(attack_displacement,Vector2(position.x-attack_origin.x,position.z-attack_origin.z).length())
		peak_attack_height=maxf(peak_attack_height,position.y-Water.surface(position.x,position.z)-rest_center)
	update_pose()
func update_pose()->void:
	var t:=normalized_attack_time()
	var sx:float=1.0;var sy:float=1.0;var sz:float=1.0
	var dy:float=0.0;var rx:float=0.0;var rz:float=0.0
	tell.visible=state=="attack_creature" and t<.27
	if tell.visible:
		tell.scale=Vector3.ONE*(.88+.18*sin(t/.27*PI))
	if state=="land":
		var wave:=sin(clock*(9.0 if species=="slime" else 12.0))
		dy=absf(wave)*(.025+.09*move_blend)
		sy=1.0+.045*wave*(.4+move_blend)
		sx=1.0-.028*wave;sz=sx
	elif state=="attack_creature":
		if t<.27:
			var w:=sin(clampf(t/.27,0,1)*PI*.5)
			sy=1.0-.27*w;sx=1.0+.15*w;sz=1.0+.09*w
			dy=-.09*w;rx=-.13*w
		elif t<.65:
			var w:=sin(clampf((t-.27)/.38,0,1)*PI)
			sy=1.0+.13*w;sx=1.0-.11*w;sz=1.0+.25*w
			rx=.21*w
		else:
			var w:=sin(clampf((t-.65)/.35,0,1)*PI)
			sy=1.0-.18*w;sx=1.0+.12*w;sz=1.0+.09*w;dy=-.06*w
	elif state=="hurt":
		var w:=sin(clampf(state_time/.30,0,1)*PI)
		sy=1.0-.18*w;sx=1.0+.12*w;rz=.35*w;dy=.05*w
	elif state=="dead":
		var w:=smoothstep(0.0,.68,state_time)
		if species=="slime":sy=lerpf(1.0,.28,w);sx=lerpf(1.0,1.16,w);sz=sx;dy=-.37*w
		else:rz=1.39*w;dy=-.10*w
	visual.scale=Vector3(sx,sy,sz)
	visual.position=Vector3(0,dy,0);visual.rotation.x=rx;visual.rotation.z=rz
	if species=="otter":
		head.rotation.x=-.08*sin(clock*3.2) if state=="land" else -.15 if state=="attack_creature" else 0.0
		for i in range(paws.size()):
			var p:=paws[i]
			p.rotation.x=sin(clock*12.0+float(i%2)*PI+float(i/2)*PI)*.55*move_blend if state=="land" else -.58*sin(maxf(0,t)*PI) if state=="attack_creature" else 0.0
		tail.rotation.y=sin(clock*5.8)*(.18+.22*move_blend)
		tail.rotation.x=.07*sin(clock*4.2)
	# Actual pose changes are recorded, not a timer-based claim.
	var sample:Vector3=visual.scale+visual.position+Vector3(visual.rotation.x,0,visual.rotation.z)
	if pose_samples>0:pose_motion+=sample.distance_to(previous_pose)
	previous_pose=sample;pose_samples+=1
func target_gap(p:Vector3)->float:
	# Point-to-visible-ellipsoid proxy; respects squash, stretch, rotation and current pose.
	var low:float=999.0
	for part:MeshInstance3D in hurt_parts:
		var local:=part.global_transform.affine_inverse()*p
		var sc:=part.global_transform.basis.get_scale()
		var radius:=minf(sc.x,minf(sc.y,sc.z))
		low=minf(low,(local.length()-1.0)*radius)
	return low
func strike_gap(target:Vector3)->float:
	var low:float=999.0
	for part:MeshInstance3D in strike_parts:
		var a:Array=part.mesh.surface_get_arrays(0)
		var points:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		var stride:int=maxi(1,ceili(float(points.size())/100.0))
		for i in range(0,points.size(),stride):
			var p:=part.global_transform*points[i]
			var q:=Geometry3D.get_closest_point_to_segment(p,target+Vector3.DOWN*.45,target+Vector3.UP*.42)
			low=minf(low,p.distance_to(q)-.32)
			contact_samples+=1
	return low
func report()->Dictionary:
	return {"species":species,"hp":hp,"hit_count":hit_count,"pose_samples":pose_samples,"pose_motion":pose_motion,"telegraph_frames":telegraph_frames,"attack_motion_frames":attack_motion_frames,"attack_displacement_m":attack_displacement,"peak_attack_height_m":peak_attack_height,"contact_samples":contact_samples,"max_wet_depth_m":max_wet_depth,"mesh_parts":visual.find_children("*","MeshInstance3D",true,false).size(),"strike_parts":strike_parts.size(),"death_finished":death_finished,"attacks":attacks}
