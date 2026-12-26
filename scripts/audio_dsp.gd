extends RefCounted
## Buffer tools shared by the sound recipes. Everything here runs on the loader
## thread, so an instance must never be used from two threads at once.
## Whole-buffer passes keep the inner loops tiny, which is what GDScript is good at.

const RATE := 22050
const HALF := RATE / 2
const TABLE := 1 << 18
const CHUNK := 1 << 16
## Spare frames around a loop.
const GUARD := 8

## Set from the main thread to make long recipes bail out while quitting.
var cancelled := false
var rng := RandomNumberGenerator.new()
var _white := PackedFloat32Array()


func _init() -> void:
	rng.seed = 42022


func buffer(seconds: float, rate := RATE) -> PackedFloat32Array:
	var data := PackedFloat32Array()
	data.resize(int(seconds*rate))
	return data


## White noise. Slicing one table is far cheaper than a random call per sample.
func noise(seconds: float, rate := RATE) -> PackedFloat32Array:
	if _white.is_empty():
		_white.resize(TABLE)
		for i in TABLE:
			_white[i] = rng.randf()*2.0-1.0
	var count := int(seconds*rate)
	var from := rng.randi_range(0,TABLE-count)
	return _white.slice(from,from+count)


## Damped partials: one two-pole recursion each, starting at zero crossing.
func strike(seconds: float, partials: Array, rate := RATE) -> PackedFloat32Array:
	var data := buffer(seconds,rate)
	var count := data.size()
	for p: Array in partials:
		var w: float = TAU*p[0]/rate
		var r := exp(-1.0/(float(p[2])*rate))
		var a := 2.0*r*cos(w)
		var b := r*r
		var y2 := 0.0
		var y1: float = p[1]*sin(w)
		for i in range(1,count):
			data[i] += y1
			var y := a*y1 - b*y2
			y2 = y1
			y1 = y
	return data


## Second order filter, in place. kind is "low", "high" or "band". A loop is
## primed with its own tail, otherwise the filter settling would click the seam.
func filter(data: PackedFloat32Array, kind: String, hz: float, q := .707, rate := RATE, looped := false) -> PackedFloat32Array:
	if cancelled:
		return data
	var w := TAU*minf(hz,rate*.45)/rate
	var alpha := sin(w)/(2.0*q)
	var c := cos(w)
	var norm := 1.0/(1.0+alpha)
	var b0 := alpha
	var b1 := 0.0
	var b2 := -alpha
	if kind == "low":
		b0 = (1.0-c)*.5
		b1 = 1.0-c
		b2 = b0
	elif kind == "high":
		b0 = (1.0+c)*.5
		b1 = -1.0-c
		b2 = b0
	b0 *= norm
	b1 *= norm
	b2 *= norm
	var a1 := -2.0*c*norm
	var a2 := (1.0-alpha)*norm
	var z1 := 0.0
	var z2 := 0.0
	if looped:
		for i in range(maxi(0,data.size()-rate/4),data.size()):
			var x := data[i]
			var y := b0*x + z1
			z1 = b1*x - a1*y + z2
			z2 = b2*x - a2*y
	for i in data.size():
		var x := data[i]
		var y := b0*x + z1
		z1 = b1*x - a1*y + z2
		z2 = b2*x - a2*y
		data[i] = y
	return data


## Band-pass whose centre glides through evenly spaced frequencies.
func swept(data: PackedFloat32Array, path: Array[float], damping: float, rate := RATE) -> PackedFloat32Array:
	if cancelled:
		return data
	var count := data.size()
	var low := 0.0
	var band := 0.0
	var f := 0.0
	for i in count:
		if i & 31 == 0:
			var at := float(i)/count*(path.size()-1)
			var k := mini(int(at),path.size()-2)
			f = 2.0*sin(PI*lerpf(path[k],path[k+1],smoothstep(0,1,at-k))/rate)
		low += f*band
		band += f*(data[i]-low-damping*band)
		data[i] = band*damping
	return data


## Linear attack, then exponential decay with time constant tau.
func decay(data: PackedFloat32Array, attack: float, tau: float, rate := RATE) -> PackedFloat32Array:
	var rise := maxi(1,int(attack*rate))
	var k := exp(-1.0/(tau*rate))
	var env := 1.0
	for i in data.size():
		if i < rise:
			data[i] *= float(i)/rise
		else:
			data[i] *= env
			env *= k
	return data


## Smooth swell which peaks at a fraction of the buffer and ends silent.
func swell(data: PackedFloat32Array, peak: float, power := 1.0) -> PackedFloat32Array:
	var count := data.size()
	for i in count:
		var t := float(i)/count
		var x := t/peak if t < peak else (1.0-t)/(1.0-peak)
		data[i] *= pow(x*x*(3.0-2.0*x),power)
	return data


## Irregular grains: snow crystals giving way one after another.
func crackle(data: PackedFloat32Array, density: float, rate := RATE) -> PackedFloat32Array:
	var level := 0.0
	var k := exp(-1.0/(.0012*rate))
	for i in data.size():
		if i & 7 == 0 and rng.randf() < density*8.0/rate:
			level = maxf(level,pow(rng.randf(),1.5))
		data[i] *= level
		level *= k
	return data


## Click-free start and a linear fade at the end.
func taper(data: PackedFloat32Array, rate: int, fade: float) -> PackedFloat32Array:
	var count := data.size()
	var tail := mini(int(fade*rate),count >> 1)
	for i in 8:
		data[i] *= i/8.0
	for i in tail:
		data[count-1-i] *= float(i)/tail
	return data


func gain(data: PackedFloat32Array, amount: float) -> PackedFloat32Array:
	for i in data.size():
		data[i] *= amount
	return data


## Add src into dst at a frame, resampled by step. Notes running past the end
## of a loop wrap to its start, which is what makes the music seamless.
func mix(dst: PackedFloat32Array, src: PackedFloat32Array, at: int, amount := 1.0, step := 1.0, wrap := false) -> void:
	if cancelled:
		return
	var size := dst.size()
	var count := src.size() if step == 1.0 else int((src.size()-1)/step)
	if not wrap:
		count = mini(count,size-at)
	if step == 1.0:
		for i in count:
			if at >= size:
				at -= size
			dst[at] += src[i]*amount
			at += 1
		return
	var pos := 0.0
	for i in count:
		if at >= size:
			at -= size
		var k := int(pos)
		var a := src[k]
		dst[at] += (a+(src[k+1]-a)*(pos-k))*amount
		pos += step
		at += 1


## One wrapped note into both ears of a stem. seconds cuts it short with a fade.
func mix_pair(left: PackedFloat32Array, right: PackedFloat32Array, src: PackedFloat32Array, at: int, amount: Vector2, step: float, seconds: float) -> void:
	if cancelled:
		return
	var size := left.size()
	var count := mini(int((src.size()-1)/step),int(seconds*RATE))
	var fade := count-int(.12*RATE)
	var a := amount.x
	var b := amount.y
	var pos := 0.0
	for i in count:
		if at >= size:
			at -= size
		var k := int(pos)
		var x := src[k]
		x += (src[k+1]-x)*(pos-k)
		if i > fade:
			x *= float(count-i)/(count-fade)
		left[at] += x*a
		right[at] += x*b
		pos += step
		at += 1


## Remove rumble, scale to a peak, soften both ends.
func shot(data: PackedFloat32Array, peak: float, rate := RATE, fade := .012) -> AudioStreamWAV:
	if cancelled:
		return AudioStreamWAV.new()
	filter(data,"high",28,.707,rate)
	taper(data,rate,fade)
	return _pack(data,PackedFloat32Array(),peak/_peak(data),rate,false)


func stereo_shot(left: PackedFloat32Array, right: PackedFloat32Array, peak: float, rate := RATE) -> AudioStreamWAV:
	if cancelled:
		return AudioStreamWAV.new()
	for data: PackedFloat32Array in [left,right]:
		filter(data,"high",28,.707,rate)
		taper(data,rate,.2)
	return _pack(left,right,peak/maxf(_peak(left),_peak(right)),rate,false)


## Loops are levelled by loudness. Peaks are only kept away from clipping.
func loop(left: PackedFloat32Array, right: PackedFloat32Array, rms: float, rate := RATE) -> AudioStreamWAV:
	if cancelled:
		return AudioStreamWAV.new()
	var sum := 0.0
	for value in left:
		sum += value*value
	var top := _peak(left)
	if not right.is_empty():
		top = maxf(top,_peak(right))
	var amount := minf(rms/sqrt(maxf(sum/maxi(1,left.size()),1e-12)),.9/top)
	return _pack(left,right,amount,rate,true)


## Equal-power blend of the tail into the head of a noise bed.
func tileable(data: PackedFloat32Array, seconds: float, rate := RATE) -> PackedFloat32Array:
	var fade := int(seconds*rate)
	var size := data.size()-fade
	for i in fade:
		var t := float(i)/fade*PI*.5
		data[i] = data[i]*sin(t) + data[size+i]*cos(t)
	return data.slice(0,size)


## Double the rate of a dark loop which was rendered cheaply.
func upsampled(data: PackedFloat32Array) -> PackedFloat32Array:
	var count := data.size()
	var out := PackedFloat32Array()
	out.resize(count*2)
	if cancelled:
		return out
	var previous := data[count-1]
	for i in count:
		var value := data[i]
		out[i*2] = (previous+value)*.5
		out[i*2+1] = value
		previous = value
	return out


func _peak(data: PackedFloat32Array) -> float:
	var sorted := data.duplicate()
	sorted.sort()
	return maxf(1e-6,maxf(-sorted[0],sorted[-1]))


func _pack(left: PackedFloat32Array, right: PackedFloat32Array, amount: float, rate: int, looped: bool) -> AudioStreamWAV:
	var scale := amount*32767.0
	var stereo := not right.is_empty()
	var count := left.size() if stereo else left.size() & ~1
	var words := PackedInt32Array()
	# Two 16-bit samples per word, then one native conversion to bytes.
	words.resize(count if stereo else count >> 1)
	for from in range(0,words.size(),CHUNK):
		if cancelled:
			break
		var to := mini(words.size(),from+CHUNK)
		if stereo:
			for i in range(from,to):
				words[i] = (int(left[i]*scale) & 0xffff) | (int(right[i]*scale) << 16)
		else:
			for i in range(from,to):
				words[i] = (int(left[i*2]*scale) & 0xffff) | (int(left[i*2+1]*scale) << 16)
	var bytes := words.to_byte_array()
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = stereo
	if looped:
		# The engine interpolates across loop points without wrapping, so the
		# frames on the far side have to be there for it to read.
		var guard := GUARD*(4 if stereo else 2)
		bytes = bytes.slice(-guard)+bytes+bytes.slice(0,guard)
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = GUARD
		wav.loop_end = GUARD+count
	wav.data = bytes
	return wav
