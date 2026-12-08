extends Node3D
# Short fairy-tale death cloud. Deterministic CPU-driven billboards; no GPU-only particles.
const DURATION:float=.72
const COUNT:int=14
var puffs:Array[MeshInstance3D]=[]
var mats:Array[StandardMaterial3D]=[]
var starts:int=0
var visible_frames:int=0
var max_visible:int=0
var finished:bool=false
func _ready()->void:
	var image:=Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
	var lobes:Array[Vector3]=[Vector3(-.32,.06,.55),Vector3(.27,.05,.57),Vector3(-.07,-.28,.59),Vector3(.02,.31,.60),Vector3(.05,0,.70)]
	for y:int in range(64):
		for x:int in range(64):
			var p:=Vector2(float(x)/63.0,float(y)/63.0)*2.0-Vector2.ONE
			var d:float=10.0
			for l:Vector3 in lobes:d=minf(d,p.distance_to(Vector2(l.x,l.y))-l.z)
			var alpha:float=1.0-smoothstep(-.12,.025,d)
			var shade:float=clampf(.93-p.y*.10,0.0,1.0)
			image.set_pixel(x,y,Color(shade,shade,shade,alpha))
	var texture:=ImageTexture.create_from_image(image)
	var quad:=QuadMesh.new();quad.size=Vector2.ONE
	for i:int in range(COUNT):
		var n:=MeshInstance3D.new();n.name="CloudPuff"+str(i);n.mesh=quad
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat:=StandardMaterial3D.new()
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
		mat.billboard_keep_scale=true
		mat.albedo_texture=texture
		n.material_override=mat;add_child(n);n.hide()
		puffs.append(n);mats.append(mat)
	hide()
func start()->void:
	if starts>0:return
	starts+=1;finished=false;show()
	advance_cloud(0.0)
func advance_cloud(age:float)->void:
	if starts==0 or finished:return
	if age>=DURATION:
		for n:MeshInstance3D in puffs:n.hide()
		hide();finished=true
		return
	var count:int=0
	for i:int in range(COUNT):
		var t:float=(age-float(i%4)*.025)/(DURATION-float(i%4)*.025)
		var n:MeshInstance3D=puffs[i]
		if t<0.0 or t>=1.0:n.hide();continue
		var a:float=float(i)*2.399963
		var ring:float=lerpf(.12,.78,1.0-pow(1.0-t,2.2))
		var radius:float=ring*(.6+.4*float(i%5)/4.0)
		n.position=Vector3(cos(a)*radius,.08+(.43+.36*float(i%4)/3.0)*t+float(i%3)*.10,sin(a)*radius)
		var size:float=lerpf(.25,.75,smoothstep(0.0,.48,t))*(.85+.24*float(i%4)/3.0)
		n.scale=Vector3(size,size,size)
		var alpha:float=smoothstep(0.0,.12,t)*(1.0-smoothstep(.34,1.0,t))*.91
		var color:=Color("#fff1d7").lerp(Color("#c4d3d7"),float(i%5)/6.0)
		color.a=alpha;mats[i].albedo_color=color
		n.visible=alpha>.01
		if n.visible:count+=1
	if count>0:visible_frames+=1
	max_visible=maxi(max_visible,count)
func report()->Dictionary:
	var visible_count:int=0
	for n:MeshInstance3D in puffs:
		if n.is_visible_in_tree():visible_count+=1
	return {"starts":starts,"visible_frames":visible_frames,"max_puffs":max_visible,"finished":finished,"remaining_puffs":visible_count}
