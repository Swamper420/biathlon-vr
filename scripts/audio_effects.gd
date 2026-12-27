extends RefCounted
## Recipes for every effect and ambience bed. Each method named in ORDER returns
## its round-robin variants. Tuned sounds stay in D so they sit on the score.

const Dsp = preload("res://scripts/audio_dsp.gd")
const RATE := Dsp.RATE
const HALF := Dsp.HALF
const CRISP := 32000
## Build order: whatever the first seconds of play need comes first.
const ORDER: Array[String] = [
	"ui_click", "ui_hover", "rifle_shot", "smg_shot", "smg_pickup", "stow", "dry_fire", "bolt_cycle", "target_hit", "target_miss",
	"start_beep", "count", "go", "ski_push", "ski_glide", "heartbeat", "wind",
	"lap_chime", "alert", "bump", "mag_in", "poles", "pole_plant", "step", "inhale", "exhale", "pass",
	"rush", "howl", "bolt_open", "bolt_close", "finish_horn", "medal",
	"crowd_bed", "hey", "cheer", "groan", "roar", "cowbell", "bird", "creak",
]

var dsp: Dsp
## Short voiced syllables, shared by all crowd sounds.
var _voices: Array[PackedFloat32Array] = []


func _init(tools: Dsp) -> void:
	dsp = tools


func make(sound: String) -> Array:
	# "pass" is a reserved word, so its recipe cannot carry the public name.
	return call("whoosh" if sound == "pass" else sound)


# ---------- rifle and range


func rifle_shot() -> Array:
	return [_crack(1.0),_crack(1.09)]


func smg_shot() -> Array:
	return [_smg_report(1.0), _smg_report(1.06), _smg_report(0.95)]


## Punchy 9mm submachine gun report with crisp mechanical bolt clack and tight tail.
func _smg_report(size: float) -> AudioStreamWAV:
	var snap := dsp.decay(dsp.filter(dsp.noise(.12, CRISP), "high", 1150, .7, CRISP), .0002, .004, CRISP)
	var body := dsp.decay(dsp.filter(dsp.noise(.14, CRISP), "band", 540 * size, .55, CRISP), .0004, .016, CRISP)
	dsp.mix(snap, body, 0, 2.8)
	var punch := dsp.decay(dsp.swept(dsp.noise(.14, CRISP), [340.0 * size, 125.0, 68.0], .5, CRISP), .0008, .024, CRISP)
	dsp.mix(snap, punch, 0, 2.4)
	var bolt := dsp.strike(.06, [[1480 * size, .34, .009], [2860 * size, .28, .006], [4420 * size, .16, .004]], CRISP)
	dsp.mix(snap, bolt, int(.014 * CRISP), 1.15)
	for i in snap.size():
		snap[i] = tanh(snap[i] * 2.1)
	var out := dsp.buffer(.42, CRISP)
	dsp.mix(out, snap, 0)
	var echo := dsp.filter(snap.duplicate(), "low", 1900, .6, CRISP)
	for tap: Vector2 in [Vector2(.058, .22), Vector2(.118, .12), Vector2(.205, .055)]:
		dsp.filter(echo, "low", 1400, .6, CRISP)
		dsp.mix(out, echo, int(tap.x * size * CRISP), tap.y)
	return dsp.shot(out, .78, CRISP, .09)


func smg_pickup() -> Array:
	var out := []
	for i in 2:
		var data := dsp.buffer(.28)
		var slide := dsp.swell(dsp.filter(dsp.noise(.09), "band", 2300 + i * 240, 1.1), .55)
		dsp.mix(data, slide, int(.01 * RATE), .45)
		var clack1 := dsp.strike(.08, [[1120 + i * 70, .55, .012], [2480, .42, .009], [4120, .24, .005]])
		var clack2 := dsp.strike(.09, [[860 + i * 50, .65, .014], [1980, .46, .010], [3580, .22, .006]])
		dsp.mix(data, clack1, int(.032 * RATE), .9)
		dsp.mix(data, clack2, int(.118 * RATE), 1.0)
		out.append(dsp.shot(data, .64))
	return out


func stow() -> Array:
	var out := []
	for i in 2:
		var data := dsp.buffer(.24)
		var thump := dsp.decay(dsp.swept(dsp.noise(.18), [230.0 + i * 20, 110.0, 62.0], .55), .004, .042)
		dsp.mix(data, thump, 0, 2.2)
		var brush := dsp.swell(dsp.filter(dsp.noise(.16), "band", 640 + i * 80, .8), .35)
		dsp.mix(data, brush, int(.012 * RATE), .55)
		var swivel := dsp.strike(.05, [[1650 + i * 90, .22, .007], [3100, .12, .004]])
		dsp.mix(data, swivel, int(.045 * RATE), .45)
		out.append(dsp.shot(dsp.filter(data, "low", 1800, .6), .58, RATE, .05))
	return out


## A .22 is a short dry snap. The valley answers with darker, later repeats.
func _crack(size: float) -> AudioStreamWAV:
	var dry := dsp.decay(dsp.filter(dsp.noise(.2,CRISP),"high",1500,.7,CRISP),.0002,.0045,CRISP)
	var body := dsp.decay(dsp.filter(dsp.noise(.2,CRISP),"band",880*size,.55,CRISP),.0004,.022,CRISP)
	dsp.mix(dry,body,0,2.3)
	var thump := dsp.decay(dsp.swept(dsp.noise(.2,CRISP),[420.0*size,150.0,90.0],.5,CRISP),.001,.034,CRISP)
	dsp.mix(dry,thump,0,1.7)
	dsp.mix(dry,dsp.strike(.1,[[3150*size,.05,.012],[4720*size,.03,.008]],CRISP),40)
	for i in dry.size():
		dry[i] = tanh(dry[i]*1.6)
	var out := dsp.buffer(1.75,CRISP)
	dsp.mix(out,dry,0)
	var echo := dsp.filter(dry.duplicate(),"high",190,.7,CRISP)
	var dark := 2600.0
	for tap: Vector2 in [Vector2(.118,.17),Vector2(.187,.13),Vector2(.301,.125),Vector2(.433,.08),Vector2(.61,.062),Vector2(.83,.04),Vector2(1.12,.024)]:
		dsp.filter(echo,"low",dark,.6,CRISP)
		dark *= .84
		dsp.mix(out,echo,int(tap.x*size*CRISP),tap.y*1.5)
	var wash := dsp.filter(dsp.filter(dsp.noise(1.7,CRISP),"low",950,.7,CRISP),"high",160,.7,CRISP)
	dsp.mix(out,dsp.decay(wash,.09,.30,CRISP),700,.085)
	return dsp.shot(out,.74,CRISP,.25)


func bolt_open() -> Array:
	return [_bolt([[.012,1.0,1.0],[.085,.7,.84]],.05,.19),_bolt([[.012,.9,1.05],[.094,.75,.8]],.055,.2)]


func bolt_close() -> Array:
	return [_bolt([[.05,.75,1.12],[.082,1.0,.93]],.03,.19),_bolt([[.054,.7,1.08],[.09,1.0,.9]],.032,.2)]


## The biathlon action is one quick straight pull: open, then home.
func bolt_cycle() -> Array:
	var out := []
	for i in 3:
		var late := i*.006
		out.append(_bolt([[.012,.75,1.0+i*.03],[.075+late,.6,.84],[.15+late,.7,1.13-i*.02],[.178+late,1.0,.92+i*.02]],.1,.32))
	return out


## Steel clacks at [time, level, pitch] over a sliding scrape.
func _bolt(hits: Array, slide: float, seconds: float) -> AudioStreamWAV:
	var out := dsp.buffer(seconds)
	for hit: Array in hits:
		var p: float = hit[2]
		var clack := dsp.strike(.09,[[1180*p,.5,.011],[2130*p,.42,.009],[3370*p,.3,.007],[5150*p,.16,.004],[430*p,.5,.009]])
		dsp.mix(clack,dsp.decay(dsp.filter(dsp.noise(.03),"high",1800),.0003,.0025),0,.8)
		dsp.mix(out,clack,int(hit[0]*RATE),hit[1])
	var scrape := dsp.swell(dsp.filter(dsp.noise(slide*1.8),"band",2700,1.1),.6)
	dsp.mix(out,scrape,int(slide*.35*RATE),.3)
	return dsp.shot(out,.62)


func dry_fire() -> Array:
	var out := dsp.strike(.09,[[2260,.5,.006],[3610,.3,.004],[640,.6,.008]])
	return [dsp.shot(out,.5)]


func mag_in() -> Array:
	var out := []
	for i in 2:
		var data := dsp.buffer(.32)
		var slide := dsp.swell(dsp.filter(dsp.noise(.13),"band",1500+i*200,1.2),.75)
		dsp.mix(data,slide,int(.01*RATE),.5)
		var seat := dsp.strike(.12,[[610,.7,.014],[1420+i*60,.4,.01],[2480,.25,.007]])
		dsp.mix(seat,dsp.decay(dsp.filter(dsp.noise(.03),"band",2200,.7),.0003,.004),0,.9)
		dsp.mix(data,seat,int(.135*RATE),1.0)
		dsp.mix(data,seat,int(.172*RATE),.3,1.35)
		out.append(dsp.shot(data,.6))
	return out


## A thick round steel plate: inharmonic modes, highest dying first, then the
## white disc flipping over behind it.
func target_hit() -> Array:
	var out := []
	for size: float in [1.0,1.031,.974]:
		var f := 1174.7*size
		var data := dsp.strike(.95,[[f,.5,.21],[f*1.503,.36,.15],[f*2.09,.3,.11],[f*2.62,.2,.075],[f*3.47,.14,.045],[f*4.31,.09,.028],[f*.502,.22,.05]])
		dsp.mix(data,dsp.decay(dsp.filter(dsp.noise(.05),"high",1400),.0003,.004),0,.7)
		var flap := dsp.strike(.09,[[330,.5,.016],[790,.4,.012],[1630,.2,.007]])
		dsp.mix(data,flap,int(.105*RATE),.45)
		dsp.mix(data,flap,int(.139*RATE),.2,1.2)
		out.append(dsp.shot(data,.8,RATE,.15))
	return out


func target_miss() -> Array:
	var out := []
	for i in 3:
		var data := dsp.decay(dsp.filter(dsp.noise(.42),"low",330+i*50,.8),.004,.055)
		dsp.gain(data,2.4)
		dsp.mix(data,dsp.decay(dsp.strike(.3,[[74.0+i*6,1,.05]]),.003,.09),0,.55)
		var spray := dsp.decay(dsp.filter(dsp.noise(.36),"band",1700,.6),.03,.085)
		dsp.mix(data,spray,int(.02*RATE),.2)
		out.append(dsp.shot(data,.62,RATE,.1))
	return out


# ---------- skiing and body


func ski_push() -> Array:
	var out := []
	for i in 5:
		var data := dsp.buffer(.46)
		dsp.mix(data,_plant(i),0,.6)
		var hiss := dsp.swept(dsp.noise(.42),[600.0,1500.0+i*130,950.0,480.0],.9)
		dsp.swell(hiss,.24+i*.02)
		dsp.mix(data,hiss,int(.03*RATE),.85)
		var grit := dsp.swell(dsp.filter(dsp.crackle(dsp.noise(.34),420),"band",2200,.7),.3)
		dsp.mix(data,grit,int(.04*RATE),.5)
		dsp.filter(data,"low",2900,.6)
		out.append(dsp.shot(data,.5,RATE,.06))
	return out


func pole_plant() -> Array:
	var out := []
	for i in 4:
		out.append(dsp.shot(_plant(i),.5))
	return out


## Carbide tip through the crust, the basket following, a little shaft ring.
func _plant(i: int) -> PackedFloat32Array:
	var data := dsp.decay(dsp.filter(dsp.noise(.16),"band",1900+i*230,.8),.0008,.012)
	var crunch := dsp.decay(dsp.filter(dsp.crackle(dsp.noise(.14),900),"band",1300+i*110,.7),.006,.04)
	dsp.mix(data,crunch,int(.006*RATE),1.3)
	dsp.mix(data,dsp.strike(.1,[[310+i*24,.25,.014],[870+i*45,.12,.009]]),0,.9)
	return data


func step() -> Array:
	var out := []
	for i in 5:
		var data := dsp.buffer(.3)
		for half in 2:
			var crunch := dsp.swell(dsp.filter(dsp.crackle(dsp.noise(.13),1100),"band",1500+i*130+half*500,.8),.3)
			dsp.mix(data,crunch,int((.005+half*.1)*RATE),1.0-half*.3)
		# Cold snow squeaks by stick-slip: a rough, quickly bending tone.
		var squeak := dsp.buffer(.09)
		var phase := 0.0
		for k in squeak.size():
			var t := float(k)/squeak.size()
			phase += (620.0+i*55+260.0*t+90.0*sin(t*31))/RATE
			squeak[k] = pow(fmod(phase,1.0),3.0)-.25
		dsp.mix(data,dsp.swell(dsp.filter(squeak,"band",1700,1.2),.5),int((.06+i*.008)*RATE),.22)
		dsp.mix(data,dsp.decay(dsp.filter(dsp.noise(.12),"low",210,.8),.006,.022),0,1.5)
		out.append(dsp.shot(data,.45,RATE,.04))
	return out


func poles() -> Array:
	var out := []
	for i in 2:
		var data := dsp.buffer(.5)
		var at := .012
		for k in 4:
			var tone := 520.0+97.0*((k*3+i)%4)
			dsp.mix(data,dsp.strike(.12,[[tone,.5,.02],[tone*2.71,.3,.012],[tone*5.2,.12,.006]]),int(at*RATE),1.0-k*.2)
			at += .045+.022*k+i*.008
		dsp.mix(data,dsp.swell(dsp.filter(dsp.crackle(dsp.noise(.3),700),"band",1500,.7),.25),int(.05*RATE),1.0)
		out.append(dsp.shot(data,.5,RATE,.06))
	return out


## Mostly felt. A little second harmonic keeps it audible on small speakers.
func heartbeat() -> Array:
	var data := dsp.buffer(.42)
	for beat: Array in [[.0,1.0,52.0],[.17,.6,60.0]]:
		var thud := dsp.buffer(.2)
		for i in thud.size():
			var t := float(i)/RATE
			var bend: float = beat[2]*(1.0+.5*exp(-t*38))*t
			thud[i] = (sin(TAU*bend)+.3*sin(TAU*bend*2.0))*minf(t*130.0,1.0)*exp(-t*24)
		dsp.mix(data,thud,int(beat[0]*RATE),beat[1])
	return [dsp.shot(dsp.filter(data,"low",260),.6,RATE,.08)]


func inhale() -> Array:
	return [_air(.75,[900.0,1500.0,2100.0],.62,.26),_air(.68,[1000.0,1650.0,2250.0],.66,.26)]


func exhale() -> Array:
	return [_air(.95,[1250.0,900.0,560.0],.2,.3),_air(1.05,[1150.0,820.0,500.0],.17,.3)]


func _air(seconds: float, path: Array[float], peak: float, level: float) -> AudioStreamWAV:
	var data := dsp.swept(dsp.noise(seconds),path,1.1)
	dsp.mix(data,dsp.filter(dsp.noise(seconds),"band",path[1]*2.1,1.6),0,.2)
	dsp.filter(data,"low",3000,.6)
	return dsp.shot(dsp.swell(data,peak),level,RATE,.1)


func bump() -> Array:
	var out := []
	for i in 2:
		var data := dsp.decay(dsp.swept(dsp.noise(.32),[300.0,130.0-i*15,70.0],.5),.002,.05)
		dsp.gain(data,2.0)
		dsp.mix(data,dsp.decay(dsp.filter(dsp.noise(.12),"band",780+i*150,.7),.001,.016),0,1.1)
		out.append(dsp.shot(data,.72,RATE,.08))
	return out


## A skier coming past: air opening up, then closing darker behind you.
func whoosh() -> Array:
	var out := []
	for i in 2:
		var data := dsp.swept(dsp.noise(.95),[380.0,950.0+i*120,1500.0+i*120,640.0,300.0],.75)
		dsp.swell(data,.46,1.6)
		var skis := dsp.swell(dsp.filter(dsp.crackle(dsp.noise(.8),380),"band",2300,.7),.5,1.5)
		dsp.mix(data,skis,int(.1*RATE),.5)
		out.append(dsp.shot(dsp.filter(data,"low",2600,.6),.55,RATE,.1))
	return out


# ---------- interface and ceremony


func ui_click() -> Array:
	return [dsp.shot(dsp.strike(.08,[[587.3,.6,.014],[1174.7,.45,.011],[2637,.14,.004]]),.4)]


func ui_hover() -> Array:
	return [dsp.shot(dsp.strike(.06,[[1760,.5,.009],[880,.25,.01]]),.16)]


func start_beep() -> Array:
	return [_beep(880,.24,.45)]


func count() -> Array:
	return [_beep(587.33,.2,.42)]


func go() -> Array:
	return [_beep(1174.66,.55,.45)]


func _beep(hz: float, seconds: float, level: float) -> AudioStreamWAV:
	var data := dsp.buffer(seconds)
	var frames := data.size()
	for i in frames:
		var t := float(i)/RATE
		var env := minf(1.0,t*160.0)*minf(1.0,(frames-i)/(RATE*.07))
		data[i] = (sin(TAU*hz*t)+.22*sin(TAU*hz*2.0*t)+.1*sin(TAU*hz*3.0*t))*env*(.75+.25*exp(-t*14))
	return dsp.shot(data,level,RATE,.02)


## Small struck bell, slightly stretched upper modes.
func _bell(hz: float, seconds: float) -> PackedFloat32Array:
	var life := seconds*.24
	return dsp.taper(dsp.strike(seconds,[[hz,.6,life],[hz*2.003,.28,life*.6],[hz*3.01,.13,life*.35],[hz*5.43,.07,life*.14]]),RATE,seconds*.4)


func lap_chime() -> Array:
	var data := dsp.buffer(1.1)
	dsp.mix(data,_bell(880,.9),0,.8)
	dsp.mix(data,_bell(1174.66,.95),int(.13*RATE),1.0)
	return [dsp.shot(data,.5,RATE,.2)]


func alert() -> Array:
	var data := dsp.buffer(.5)
	for i in 2:
		var note := dsp.strike(.24,[[698.5-i*111.2,.6,.09],[1397.0-i*222.4,.3,.05],[2095.5-i*333.6,.2,.035]])
		dsp.mix(data,dsp.taper(note,RATE,.12),int(i*.16*RATE))
	return [dsp.shot(data,.5,RATE,.08)]


## Three pickups and a held D major chord on soft brass.
func finish_horn() -> Array:
	var data := dsp.buffer(2.5)
	var line := [[0.0,220.0,.13,.8],[.15,220.0,.13,.7],[.3,293.66,.13,.85],
		[.47,293.66,1.6,.8],[.47,369.99,1.6,.62],[.47,440.0,1.6,.62],[.47,587.33,1.6,.6],[.47,146.83,1.6,.7]]
	for note: Array in line:
		dsp.mix(data,_brass(note[1],note[2]),int(note[0]*RATE),note[3])
	for tap: Vector2 in [Vector2(.17,.2),Vector2(.31,.13)]:
		dsp.mix(data,dsp.filter(data.duplicate(),"low",1500),int(tap.x*RATE),tap.y)
	return [dsp.shot(data,.6,RATE,.3)]


## Harmonics bloom after the attack, which is what makes it read as brass.
func _brass(hz: float, hold: float) -> PackedFloat32Array:
	var data := dsp.buffer(hold+.3)
	var hold_frames := int(hold*RATE)
	var phase := 0.0
	for i in data.size():
		var t := float(i)/RATE
		phase += hz*(1.0+.0035*sin(TAU*5.2*t)*minf(1.0,t*2.0))/RATE
		var w := TAU*phase
		var env := minf(1.0,t*34.0)*(.8+.2*exp(-t*9))
		if i > hold_frames:
			env *= exp(-(t-hold)*17)
		var open := env*env
		data[i] = env*(sin(w)+open*(.62*sin(w*2.0)+.42*sin(w*3.0)+open*(.24*sin(w*4.0)+.15*sin(w*5.0)+.08*sin(w*6.0))))
	return data


func medal() -> Array:
	var data := dsp.buffer(2.7)
	var at := 0.0
	for hz: float in [587.33,739.99,880.0,1174.66]:
		dsp.mix(data,_bell(hz,1.1),int(at*RATE),.7)
		at += .115
	for hz: float in [587.33,880.0,1479.98,1760.0]:
		dsp.mix(data,_bell(hz,2.0),int((at+.09)*RATE),.55)
	return [dsp.shot(data,.6,RATE,.4)]


# ---------- continuous beds


## Soft powder below, a brighter edge scraping ice above.
func ski_glide() -> Array:
	var low := dsp.filter(dsp.noise(3.3),"band",520,.5)
	var edge := dsp.filter(dsp.noise(3.3),"band",2600,.6)
	var grain := dsp.filter(dsp.crackle(dsp.noise(3.3),260),"band",1900,.7)
	dsp.mix(low,edge,0,.3)
	dsp.mix(low,grain,0,.7)
	return [dsp.loop(dsp.tileable(low,.3),PackedFloat32Array(),.14)]


func wind() -> Array:
	return [_bed(9.4,func(data: PackedFloat32Array) -> void:
		dsp.filter(dsp.filter(data,"low",330,.6,HALF),"high",55,.6,HALF),.14)]


## Resonant moan, only heard in strong gusts.
func howl() -> Array:
	return [_bed(7.6,func(data: PackedFloat32Array) -> void:
		dsp.swept(data,[410.0,560.0,470.0,690.0,520.0,410.0],.16,HALF),.12)]


## Air tearing past the ears at speed.
func rush() -> Array:
	return [_bed(6.3,func(data: PackedFloat32Array) -> void:
		dsp.filter(dsp.filter(data,"band",750,.45,HALF),"low",2600,.7,HALF),.14)]


## Independent ears give the bed its width.
func _bed(seconds: float, shape: Callable, rms: float) -> AudioStreamWAV:
	var ears: Array[PackedFloat32Array] = []
	for ear in 2:
		var data := dsp.noise(seconds,HALF)
		shape.call(data)
		ears.append(dsp.tileable(data,1.2,HALF))
	return dsp.loop(ears[0],ears[1],rms,HALF)


# ---------- crowd


## A glottal pulse through three vowel formants. bend tilts the pitch over time.
func _voice(hz: float, seconds: float, vowel: Array, bend: float) -> PackedFloat32Array:
	var source := dsp.buffer(seconds)
	var phase := 0.0
	for i in source.size():
		var t := float(i)/source.size()
		phase += hz*(1.0+bend*(t-.35)+.012*sin(t*seconds*37))/RATE
		var p := fmod(phase,1.0)
		source[i] = (p*p*3.0-1.0)
	dsp.mix(source,dsp.noise(seconds),0,.12)
	var out := dsp.buffer(seconds)
	for k in 3:
		dsp.mix(out,dsp.filter(source.duplicate(),"band",vowel[k],[5.0,8.0,9.0][k]),0,[1.0,.7,.3][k])
	return dsp.swell(out,.3,.7)


const AH := [760.0,1220.0,2550.0]
const EH := [560.0,1750.0,2500.0]
const OH := [470.0,860.0,2400.0]


func _syllables() -> Array[PackedFloat32Array]:
	if _voices.is_empty():
		for hz: float in [118.0,146.0,214.0,262.0]:
			_voices.append(_voice(hz,.55,AH,.25))
			_voices.append(_voice(hz*1.06,.55,EH,.18))
	return _voices


## Scatter many voices over time. early > 1 bunches them at the front.
func _throng(seconds: float, bank: Array[PackedFloat32Array], people: int, early: float, pitch: Vector2, wrap := false) -> PackedFloat32Array:
	var out := dsp.buffer(seconds)
	for i in people:
		if dsp.cancelled:
			break
		var tuning := dsp.rng.randf_range(pitch.x,pitch.y)
		var room := seconds if wrap else maxf(.02,seconds-.55/tuning)
		var at := pow(dsp.rng.randf(),early)*room
		var near := dsp.rng.randf()
		dsp.mix(out,bank[dsp.rng.randi()%bank.size()],int(at*RATE),.15+.85*near*near*near,tuning,wrap)
	return out


## Distance: air takes the top, stands and snowbanks smear the rest.
func _far(data: PackedFloat32Array, cutoff: float, wrap := false) -> PackedFloat32Array:
	dsp.filter(data,"low",cutoff,.6,RATE,wrap)
	dsp.filter(data,"high",170,.707,RATE,wrap)
	var copy := data.duplicate()
	for tap: Vector2 in [Vector2(.031,.5),Vector2(.067,.38),Vector2(.113,.26)]:
		dsp.mix(data,copy,int(tap.x*RATE),tap.y,1.0,wrap)
	return data


func _claps(out: PackedFloat32Array, total: int, early: float, level: float) -> void:
	var hands: Array[PackedFloat32Array] = []
	for i in 5:
		hands.append(dsp.decay(dsp.filter(dsp.noise(.06),"band",950+i*190,1.1),.0006,.009))
	for i in total:
		var at := pow(dsp.rng.randf(),early)*(out.size()-RATE*.08)
		dsp.mix(out,hands[i%5],int(at),level*dsp.rng.randf_range(.2,1.0))


func crowd_bed() -> Array:
	var murmur: Array[PackedFloat32Array] = []
	for hz: float in [104.0,127.0,188.0,221.0]:
		murmur.append(_voice(hz,.24,OH,-.12))
		murmur.append(_voice(hz*1.09,.19,EH,.1))
	var data := _throng(8.0,murmur,330,1.0,Vector2(.8,1.25),true)
	_far(data,1500,true)
	return [dsp.loop(data,PackedFloat32Array(),.12)]


## Short united shout which greets every falling target.
func hey() -> Array:
	var out := []
	for i in 2:
		var data := _throng(1.15,_syllables(),46,2.6,Vector2(.88,1.3))
		_claps(data,26,.8,.5)
		out.append(dsp.shot(_far(data,3200),.62,RATE,.3))
	return out


func cheer() -> Array:
	var data := _throng(2.9,_syllables(),130,1.7,Vector2(.85,1.45))
	_claps(data,150,1.1,.8)
	return [dsp.shot(_far(data,3200),.66,RATE,.8)]


func groan() -> Array:
	var bank: Array[PackedFloat32Array] = []
	for hz: float in [112.0,139.0,196.0]:
		bank.append(_voice(hz,.95,OH,-.34))
	var data := _throng(1.7,bank,40,2.4,Vector2(.85,1.2))
	return [dsp.shot(_far(data,2000),.55,RATE,.5)]


func roar() -> Array:
	var data := _throng(5.6,_syllables(),380,1.35,Vector2(.85,1.5))
	_claps(data,420,.95,1.0)
	var wash := dsp.swell(dsp.filter(dsp.noise(5.6),"band",1000,.6),.12)
	dsp.mix(data,wash,0,.5)
	return [dsp.shot(_far(data,3300),.75,RATE,1.6)]


func cowbell() -> Array:
	var out := []
	for i in 2:
		var f := 548.0+i*92.0
		var clank := dsp.strike(.4,[[f,.6,.075],[f*1.504,.5,.06],[f*2.63,.22,.035],[f*3.91,.12,.02]])
		var data := dsp.buffer(1.7)
		var at := .01
		var k := 0
		while at < 1.3:
			dsp.mix(data,clank,int(at*RATE),(.5+.5*(k&1))*(1.0-at*.55),dsp.rng.randf_range(.985,1.015))
			at += dsp.rng.randf_range(.085,.15)
			k += 1
		out.append(dsp.shot(dsp.filter(data,"low",3400,.6),.5,RATE,.2))
	return out


# ---------- out on the loop


## A willow tit's falling notes, then a hoarse raven far away.
func bird() -> Array:
	var tit := dsp.buffer(1.3)
	var raven := dsp.buffer(1.2)
	for k in 3:
		_chirp(tit,.02+k*.33,.24,3650.0-k*70,3420.0-k*70,0.0)
	for k in 2:
		_chirp(raven,.02+k*.48,.33,640.0,520.0,1.0)
	dsp.filter(raven,"band",1150,.8)
	return [dsp.shot(tit,.3,RATE,.05),dsp.shot(raven,.45,RATE,.1)]


func _chirp(out: PackedFloat32Array, at: float, seconds: float, from: float, to: float, rough: float) -> void:
	var data := dsp.buffer(seconds)
	var phase := 0.0
	for i in data.size():
		var t := float(i)/data.size()
		phase += lerpf(from,to,t)/RATE
		var tone := sin(TAU*phase)
		if rough > 0:
			tone = (fmod(phase,1.0)*2.0-1.0)*(.55+.45*sin(TAU*phase*.127))
		data[i] = tone
	dsp.mix(out,dsp.swell(data,.3),int(at*RATE))


## A trunk flexing in the frost: slow irregular stick-slip knocks.
func creak() -> Array:
	var out := []
	for i in 2:
		var knock := dsp.strike(.08,[[290.0+i*60,.6,.012],[710.0+i*90,.4,.008],[1380,.16,.005]])
		var data := dsp.buffer(1.5)
		var at := .01
		while at < 1.3:
			dsp.mix(data,knock,int(at*RATE),(.3+.7*sin(PI*at/1.35))*dsp.rng.randf_range(.6,1),dsp.rng.randf_range(.95,1.06))
			at += lerpf(.034,.011,sin(PI*at/1.35))*dsp.rng.randf_range(.8,1.25)
		out.append(dsp.shot(data,.4,RATE,.1))
	return out
