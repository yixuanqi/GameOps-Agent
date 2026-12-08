extends AudioStreamPlayer3D

# Original synthesis for the bowl scene. The opening leaves the bass answer out.
static func sample(kind: String) -> AudioStreamWAV:
	var rate := 16000
	var duration := 2.4 if kind=="ending" else 1.5
	var count := roundi(duration*rate)
	var bytes := PackedByteArray()
	bytes.resize(2*count)
	var noise := RandomNumberGenerator.new()
	noise.seed=4317
	var last := 0.
	for i in range(count):
		var t := float(i)/rate
		var v := 0.
		if kind=="cloth" or kind=="pour":
			var rough := noise.randf_range(-1.,1.)
			last=lerpf(last,rough,.19)
			if kind=="cloth":
				for start: float in [.06,.32]:
					var age := t-start
					if age>0: v+=last*exp(-age*16.)*minf(1.,age/.025)
			else:
				v=last*.68*minf(1.,t/.16)*clampf((.96-t)/.22,0,1)
				if t>.98:
					var age := t-.98
					v+=.40*exp(-age*21.)*sin(TAU*185.*age)
		else:
			var starts := [.03,.29,.68,1.15]
			var pitches := [349.23,440.,392.,174.61]
			for j in range(4 if kind=="ending" else 3):
				var age := t-float(starts[j])
				if age>=0:
					var ph := TAU*float(pitches[j])*age
					v+=minf(1.,age/.006)*exp(-age*(4. if j==3 else 7.))*(.55*sin(ph)+.18*sin(2*ph)+.1*sin(3*ph))
		bytes.encode_s16(i*2,roundi(clampf(v,-1,1)*20000))
	var wav := AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=rate
	wav.data=bytes
	return wav
