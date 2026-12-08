extends Node3D
# Original River Lab synthesis. No samples, external melody or recordings.
var motif := AudioStreamPlayer3D.new()
var drops := AudioStreamPlayer3D.new()
var hollow := AudioStreamPlayer3D.new()

func sound(kind: String, seconds: float, looped: bool) -> AudioStreamWAV:
	var rate := 16000
	var count := roundi(rate*seconds)
	var bytes := PackedByteArray()
	bytes.resize(count*2)
	for i in range(count):
		var t := float(i)/rate
		var value := 0.
		if kind=="motif":
			for j in range(3):
				var age := t-float([.06,.38,.84][j])
				if age>=0:
					var phase := TAU*float([392.,523.25,466.16][j])*age
					value+=exp(-age*11)*minf(1.,age/.005)*(.55*sin(phase)+.16*sin(2.74*phase))
					value+=exp(-age*4)*minf(1.,age/.12)*.18*sin(phase+.26*sin(phase*1.012))
		else:
			var age := fmod(t,.83) if kind=="drop" else fmod(t,1.31)
			if kind=="drop":
				value=exp(-age*25)*minf(1.,age/.006)*sin(TAU*(710*age+11*(1-exp(-age*33))))
			else:
				value=exp(-age*7)*minf(1.,age/.008)*(.65*sin(TAU*137*age)+.28*sin(TAU*292*age))
		bytes.encode_s16(i*2,roundi(clampf(value,-1,1)*14500))
	var stream := AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate=rate
	stream.data=bytes
	if looped:
		stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
		stream.loop_end=count
	return stream

func _ready() -> void:
	for voice in [motif,drops,hollow]: add_child(voice)
	motif.stream=sound("motif",2.2,false)
	motif.position=Vector3(-14,1,-6)
	motif.unit_size=5
	drops.stream=sound("drop",2.49,true)
	drops.position=Vector3(0,.3,-1.8)
	hollow.stream=sound("wood",2.62,true)
	hollow.position=Vector3(0,.25,1.8)
	for voice in [drops,hollow]:
		voice.unit_size=3
		voice.volume_db=-80

func mix(music: bool, db: float, distance: float, side: int, enabled: bool) -> void:
	motif.volume_db=db-3-24*(1-smoothstep(2.,7.,distance)) if music and db> -48 else -80
	drops.volume_db=db+(-1 if side<0 else -7) if db> -48 else -80
	hollow.volume_db=db+(-1 if side>0 else -13) if db> -48 else -80
	if enabled and distance<12:
		for voice in [drops,hollow]:
			if not voice.playing: voice.play()
	elif distance>14:
		drops.stop()
		hollow.stop()
