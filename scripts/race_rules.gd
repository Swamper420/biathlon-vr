extends RefCounted
## What distinguishes the race formats. Shared by the player, bots and LAN peers.
## Visits to the range. One more lap leads from the last of them to the finish.
const STAGES := {"sprint": 2, "individual": 4, "pursuit": 3}


static func stages(mode: String) -> int:
	return STAGES.get(mode,4)


static func laps(mode: String) -> int:
	return stages(mode)+1


## Pursuit shoots prone, prone, standing. Everything else alternates.
static func standing(mode: String, lap: int) -> bool:
	return lap >= 3 if mode == "pursuit" else lap % 2 == 0


## Seconds each racer waits after the clock starts. Bots are spread on both
## sides of the humans, who share one gap so a LAN pursuit stays fair.
static func gaps(mode: String, ids: Array, bots: int, race_seed: int) -> Dictionary:
	var result := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = race_seed
	var gap := 0.0
	var ahead := ceili(bots*.5) if mode == "pursuit" else 0
	for i in bots:
		if i == ahead:
			gap = _assign(result,ids,gap,rng,mode)
		result[-i-1] = gap
		if mode == "pursuit":
			gap += rng.randf_range(1.8,4.2)
	if ahead >= bots:
		_assign(result,ids,gap,rng,mode)
	return result


static func _assign(result: Dictionary, ids: Array, gap: float, rng: RandomNumberGenerator, mode: String) -> float:
	for id: int in ids:
		result[id] = gap
	return gap + (rng.randf_range(1.8,4.2) if mode == "pursuit" else 0.0)
