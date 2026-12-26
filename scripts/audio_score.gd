extends RefCounted
## The original score, rendered as loops of one 16-bar cycle in D dorian.
## A bar lasts 47250 frames both as 3/4 at 84 (menu) and as 4/4 at 112 (skiing),
## so every stem shares the same harmony and can fade over another mid-phrase.

const Dsp = preload("res://scripts/audio_dsp.gd")
const RATE := Dsp.RATE
const HALF := Dsp.HALF
const BAR := 47250
const BARS := 16
const ORDER: Array[String] = ["pad", "arp", "lead", "bass", "pulse", "drums", "range", "finale"]
## [first bar, bars, bass note, chord tones low to high]
const CHORDS := [
	[0,2,38,[50,57,64,65,69]],   # Dm9
	[2,2,41,[53,57,60,67,69]],   # F add9
	[4,2,36,[48,55,62,64,67]],   # C add9
	[6,2,43,[50,55,59,62,69]],   # G add9
	[8,2,34,[46,53,57,62,65]],   # Bb maj7
	[10,2,41,[48,53,60,65,67]],  # F add9
	[12,1,43,[50,55,58,62,65]],  # Gm7
	[13,1,45,[52,55,60,64,67]],  # Am7
	[14,2,38,[50,57,62,64,69]],  # D sus2
]
## [bar, bars held, note]: a slow herding-call tune, leaving room to breathe.
const TUNE := [
	[0.0,1.0,74],[1.0,.5,76],[1.5,.5,77],[2.0,.75,76],[2.75,.25,72],[3.0,.9,69],
	[4.0,.5,67],[4.5,.5,72],[5.0,.9,74],[6.0,.5,71],[6.5,.5,74],[7.0,.8,69],
	[8.0,.5,74],[8.5,.5,77],[9.0,.75,81],[9.75,.25,79],[10.0,.9,77],[11.0,.7,72],
	[12.0,.5,74],[12.5,.5,70],[13.0,.5,72],[13.5,.5,76],[14.0,1.6,74],
]

var dsp: Dsp
var _strings: Array = []


func _init(tools: Dsp) -> void:
	dsp = tools


func make(stem: String) -> Array:
	return [call(stem)]


func _hz(note: float) -> float:
	return 440.0*pow(2.0,(note-69.0)/12.0)


## Plucked strings by a damped delay line. Half-sample lengths need no tuning
## filter; other pitches are resampled from the nearest string.
func _pluck(left: PackedFloat32Array, right: PackedFloat32Array, note: int, at: int, amount: Vector2, seconds := 1.9) -> void:
	if _strings.is_empty():
		for period: int in [149,100,66,44,30,21]:
			_strings.append([float(RATE)/(period+.5),_string(period)])
	var hz := _hz(note)
	var best: Array = _strings[0]
	for string: Array in _strings:
		if absf(log(string[0]/hz)) < absf(log(best[0]/hz)):
			best = string
	dsp.mix_pair(left,right,best[1],posmod(at,left.size()),amount,hz/float(best[0]),seconds)


func _string(period: int) -> PackedFloat32Array:
	var data := dsp.buffer(2.1)
	var grit := dsp.filter(dsp.noise(.03),"low",2400)
	# A plucked triangle displacement with a touch of finger noise.
	for i in period:
		var x := float(i)/period
		data[i] = (x/.22 if x < .22 else (1.0-x)/.78) - .5 + grit[i]*.35
	var keep := exp(-float(period)/(RATE*.62))
	for i in range(period+1,data.size()):
		data[i] = keep*.5*(data[i-period]+data[i-period-1])
	dsp.filter(data,"high",90)
	dsp.filter(data,"low",3600)
	var fade := int(.25*RATE)
	for i in fade:
		data[data.size()-1-i] *= float(i)/fade
	for i in 24:
		data[i] *= i/24.0
	var top := 0.0
	for i in 2000:
		top = maxf(top,absf(data[i]))
	return dsp.gain(data,1.0/top)


## Warm strings from a short chorus loop, enveloped per chord.
func pad() -> AudioStreamWAV:
	var ears: Array[PackedFloat32Array] = []
	for ear in 2:
		var tone := _ensemble(ear)
		var out := dsp.buffer(float(BAR*BARS)/RATE,HALF)
		for chord: Array in CHORDS:
			var tones: Array = chord[3]
			for k in tones.size():
				if dsp.cancelled:
					break
				var wide := .75 if (k+ear)%2 == 0 else 1.0
				_sustain(out,tone,_hz(tones[k])/196.0,int(chord[0])*BAR/2,int(chord[1])*BAR/2,wide*(1.0-.09*k))
			_sustain(out,tone,_hz(int(chord[2])+12)/196.0,int(chord[0])*BAR/2,int(chord[1])*BAR/2,.7)
		ears.append(dsp.upsampled(dsp.filter(out,"low",1500,.6,HALF,true)))
	return dsp.loop(ears[0],ears[1],.11)


## Two seconds of G3 whose detuned voices all complete whole cycles.
func _ensemble(ear: int) -> PackedFloat32Array:
	var data := dsp.buffer(2.0,HALF)
	var count := data.size()
	for cycles: int in [392,391+ear*2]:
		if dsp.cancelled:
			break
		var start := dsp.rng.randf()
		for i in count:
			var w := TAU*(float(i*cycles)/count+start)
			data[i] += sin(w)+.42*sin(2*w)+.26*sin(3*w)+.13*sin(4*w)+.07*sin(5*w)
	return data


func _sustain(dst: PackedFloat32Array, tone: PackedFloat32Array, step: float, at: int, hold: int, amount: float) -> void:
	var size := dst.size()
	var span := tone.size()
	var rise := int(.9*HALF)
	var fall := int(1.5*HALF)
	var pos := 0.0
	var env := 0.0
	if dsp.cancelled:
		return
	for i in hold+fall:
		if i < rise:
			env = float(i)/rise
		elif i > hold:
			env = 1.0-float(i-hold)/fall
		var k := int(pos)
		var a := tone[k]
		var b := tone[k+1 if k+1 < span else 0]
		dst[at] += (a+(b-a)*(pos-k))*env*env*(3.0-2.0*env)*amount
		pos += step
		if pos >= span:
			pos -= span
		at += 1
		if at >= size:
			at -= size


func _chord_at(bar: int) -> Array:
	for chord: Array in CHORDS:
		if bar < int(chord[0])+int(chord[1]):
			return chord
	return CHORDS[-1]


## Menu: a zither rolling in three, notes drifting between the ears.
func arp() -> AudioStreamWAV:
	var left := dsp.buffer(float(BAR*BARS)/RATE)
	var right := left.duplicate()
	var shapes := [[0,2,3,4,3,2],[0,1,3,4,-1,2],[0,2,4,3,1,-1],[1,2,3,-1,4,3]]
	for bar in BARS:
		if dsp.cancelled:
			break
		var tones: Array = _chord_at(bar)[3]
		var shape: Array = shapes[(bar*3+bar/4)%4]
		for k in 6:
			if shape[k] < 0:
				continue
			var note: int = tones[shape[k]] + 12
			var at := bar*BAR + k*BAR/6 + dsp.rng.randi_range(-70,70)
			var amount := (.8 if k == 0 else .5)*dsp.rng.randf_range(.8,1.0)
			var side := .5+.32*sin(bar*1.3+k*2.1)
			_pluck(left,right,note,at,amount*Vector2(sqrt(1.0-side),sqrt(side)))
			# One soft answer from the far side.
			_pluck(left,right,note,at+BAR/4,amount*.22*Vector2(side,1.0-side),.9)
	return dsp.loop(left,right,.085)


## Skiing: muted strings in 3+3+2, the rhythm of a skating stride.
func pulse() -> AudioStreamWAV:
	var left := dsp.buffer(float(BAR*BARS)/RATE)
	var right := left.duplicate()
	var shape := [0,3,2,0,4,2,3,2]
	var accent := [1.0,.45,.55,.9,.42,.55,.85,.45]
	for bar in BARS:
		if dsp.cancelled:
			break
		var tones: Array = _chord_at(bar)[3]
		for k in 8:
			var note: int = tones[shape[(k+(bar&1)*3)%8]] + (12 if k%3 == 1 else 0)
			var at := bar*BAR + k*BAR/8
			var amount: float = accent[k]*dsp.rng.randf_range(.85,1.0)
			_pluck(left,right,note,at,amount*(Vector2(.75,.42) if k&1 else Vector2(.42,.75)),.55)
	return dsp.loop(left,right,.085)


func bass() -> AudioStreamWAV:
	var out := dsp.buffer(float(BAR*BARS)/RATE,HALF)
	var tone := PackedFloat32Array()
	tone.resize(HALF)
	# 55 whole cycles, so the note body can be read as a loop.
	for i in tone.size():
		var w := TAU*55.0*i/tone.size()
		tone[i] = sin(w)+.5*sin(2*w)+.22*sin(3*w)+.08*sin(4*w)
	for bar in BARS:
		if dsp.cancelled:
			break
		var root: int = _chord_at(bar)[2]
		for k: int in [0,3,6]:
			var note := root + (7 if k == 6 and bar&1 else 0)
			_thrum(out,tone,_hz(note)/55.0,(bar*BAR+k*BAR/8)/2,1.0 if k == 0 else .72)
	return dsp.loop(dsp.upsampled(out),PackedFloat32Array(),.11)


func _thrum(dst: PackedFloat32Array, tone: PackedFloat32Array, step: float, at: int, amount: float) -> void:
	var size := dst.size()
	var span := tone.size()-1
	var pos := 0.0
	var frames := int(.72*HALF)
	for i in frames:
		var k := int(pos)
		var env := minf(1.0,i/110.0)*exp(-i/(HALF*.3))*minf(1.0,(frames-i)/500.0)
		dst[(at+i)%size] += (tone[k]+(tone[k+1]-tone[k])*(pos-k))*env*amount
		pos += step
		if pos >= span:
			pos -= span


## Four bars of frame drum and brushes. Light enough to sit under breathing.
func drums() -> AudioStreamWAV:
	var out := dsp.buffer(float(BAR*4)/RATE)
	var skin := dsp.buffer(.4)
	for i in skin.size():
		var t := float(i)/RATE
		skin[i] = sin(TAU*(58.0*t+1.5*(1.0-exp(-t*30))))*minf(1.0,t*300)*exp(-t*15)
	var tap := dsp.strike(.2,[[205,.5,.035],[331,.3,.024]])
	dsp.mix(tap,dsp.decay(dsp.filter(dsp.noise(.12),"band",1500,.6),.001,.018),0,.5)
	var brush := dsp.swell(dsp.filter(dsp.noise(.1),"band",4300,.7),.3)
	for bar in 4:
		var from := bar*BAR
		for k: int in [0,8]:
			dsp.mix(out,skin,from+k*BAR/16,1.0 if k == 0 else .8,1.0,true)
		if bar&1:
			dsp.mix(out,skin,from+11*BAR/16,.45,1.0,true)
		for k: int in [4,12]:
			dsp.mix(out,tap,from+k*BAR/16,.42,1.0,true)
		if bar == 3:
			dsp.mix(out,tap,from+14*BAR/16,.25,1.2,true)
			dsp.mix(out,tap,from+15*BAR/16,.3,1.1,true)
		for k in 8:
			dsp.mix(out,brush,from+k*BAR/8,.34 if k&1 else .16,1.0,true)
	return dsp.loop(out,PackedFloat32Array(),.085)


## A wooden flute. Vibrato arrives late, breath follows the note.
func lead() -> AudioStreamWAV:
	var out := dsp.buffer(float(BAR*BARS)/RATE,HALF)
	for note: Array in TUNE:
		if dsp.cancelled:
			break
		_flute(out,_hz(note[2]),int(note[0]*BAR/2),float(note[1])*BAR/RATE)
	# A quiet answer from the valley.
	dsp.mix(out,dsp.filter(out.duplicate(),"low",1300,.6,HALF,true),int(.42*HALF),.24,1.0,true)
	return dsp.loop(dsp.upsampled(out),PackedFloat32Array(),.075)


func _flute(dst: PackedFloat32Array, hz: float, at: int, hold: float) -> void:
	if dsp.cancelled:
		return
	var size := dst.size()
	var breath := dsp.filter(dsp.noise(hold+.4,HALF),"band",hz*2.0,1.5,HALF)
	var phase := 0.0
	for i in breath.size():
		var t := float(i)/HALF
		phase += hz*(1.0+.0045*sin(TAU*4.7*t)*clampf(t*2.0-.5,0,1))/HALF
		var w := TAU*phase
		var env := smoothstep(0.0,.11,t)*(1.0-smoothstep(hold-.05,hold+.34,t))
		dst[(at+i)%size] += (sin(w)+.2*sin(2*w)+.09*sin(3*w)+breath[i]*.1)*env*(.85+.15*sin(PI*minf(1,t/hold)))


## The range: an open fifth breathing slowly over a resting pulse.
func range() -> AudioStreamWAV:
	var ears: Array[PackedFloat32Array] = []
	var seconds := float(BAR*4)/RATE
	for ear in 2:
		var out := dsp.buffer(seconds,HALF)
		var size := out.size()
		# Whole cycles per loop. Neighbouring counts beat once or twice per cycle.
		for part: Array in [[629,1.0],[630+ear,.7],[943,.55],[944+ear,.4],[1258,.24],[1886+ear,.12],[2829,.045]]:
			if dsp.cancelled:
				break
			var cycles: float = part[0]
			var amount: float = part[1]
			var start := dsp.rng.randf()*TAU
			var w := TAU*cycles/size
			for i in size:
				out[i] += sin(w*i+start)*amount
		for i in size:
			out[i] *= .8+.2*cos(TAU*float(i)/size)
		for beat in 8:
			for thump: Vector2 in [Vector2(0,1.0),Vector2(.27,.55)]:
				var from := beat*size/8+int(thump.x*HALF)
				for i in int(.24*HALF):
					var t := float(i)/HALF
					out[(from+i)%size] += sin(TAU*(50.0*t+.7*(1.0-exp(-t*35))))*minf(1,t*90)*exp(-t*22)*(1.0-t/.24)*thump.y*2.1
		ears.append(dsp.upsampled(dsp.filter(out,"low",700,.6,HALF,true)))
	return dsp.loop(ears[0],ears[1],.09)


## Bb, C, and home to a bright D major which is allowed to ring.
func finale() -> AudioStreamWAV:
	var ears: Array[PackedFloat32Array] = []
	var length := float(BAR*4)/RATE
	var cadence := [[0.0,.5,34,[53,58,62,65]],[.5,.5,36,[55,60,64,67]],[1.0,2.1,38,[57,62,66,69,74]]]
	for ear in 2:
		var tone := _ensemble(ear)
		var low := dsp.buffer(length,HALF)
		for chord: Array in cadence:
			var at := int(chord[0]*BAR/2)
			var tones: Array = chord[3]
			for note: int in [chord[2]+12]+tones:
				_sustain(low,tone,_hz(note)/196.0,at,int(chord[1]*BAR/2),.55)
			_flute(low,_hz(tones[-1]+12),at,float(chord[1])*BAR/RATE)
		ears.append(dsp.upsampled(dsp.filter(low,"low",2400,.6,HALF)))
	for chord: Array in cadence:
		var tones: Array = chord[3]
		for k in 4 if chord[1] < 1 else 12:
			var note: int = tones[k%tones.size()]+(24 if k >= tones.size() else 12)
			var amount := 1.5*(1.0-k*.05)*(Vector2(1,.6) if k&1 else Vector2(.6,1))
			_pluck(ears[0],ears[1],mini(note,93),int((chord[0]+k/8.0)*BAR),amount)
	return dsp.stereo_shot(ears[0],ears[1],.6)
