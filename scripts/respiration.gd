extends RefCounted
## Local animation model. Incoming mic energy only influences phase and intensity.
## Silence always returns to an effort-based cycle. No breath hold bonus.
var chest := 0.0
var vapor := 0.0
var pulse := 0.0
var phase := .33
var settling := false
var beat := 0.0
var _driven := false
var _quiet := 10.0


func advance(delta: float, bpm: float, live: bool, exhale: float) -> void:
	var effort := clampf((bpm-72.0)/106.0,0,1)
	var duration := lerpf(4.2,1.48,effort)
	beat = fmod(beat + delta*bpm/60.0,1.0)
	pulse = exp(-beat*16) + .27*exp(-absf(beat-.23)*34)
	_quiet += delta
	phase = fmod(phase + delta/duration,1.0)
	if live and exhale > .15:
		if not _driven:
			phase = .38
		_driven = true
		_quiet = 0.0
	elif not live or exhale < .055:
		if _driven:
			phase = .83
		_driven = false

	# A brief still interval follows each out-breath before the next inhale.
	var height := smoothstep(.02,.38,phase) - smoothstep(.38,.84,phase)
	var flow := sin(PI*clampf((phase-.38)/.46,0,1))
	if live and _quiet < duration:
		flow = exhale
		if _driven:
			phase = minf(phase,.82)
			height = minf(height,1.0-.65*exhale)
	chest = lerpf(chest, height, 1.0-exp(-delta*11))
	vapor = lerpf(vapor,flow*(.72+.28*effort),1.0-exp(-delta*15))
	settling = chest < .13 and vapor < .12
