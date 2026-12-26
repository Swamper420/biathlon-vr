extends RefCounted
## The fictional field. Every athlete wins and loses races in a different way.
## pace and climb scale skiing, prone and standing are hit chances with a calm
## pulse, tempo is seconds per shot, patience is how much they ease off before
## the range, start and finish shape their effort over the race, line is the
## preferred distance from the trail center and nerve steadies the last shot.
const NAME_LENGTH := 14
const ROSTER := [
	{"name": "K. Vellin", "trait": "fast skier, wild shot", "pace": 1.045, "climb": .9, "prone": .82, "standing": .74, "tempo": 2.1, "patience": .2, "start": 1.02, "finish": .99, "line": 2.4, "nerve": .4},
	{"name": "T. Oskray", "trait": "steady marksman", "pace": .965, "climb": 1.0, "prone": .97, "standing": .93, "tempo": 2.7, "patience": .9, "start": .99, "finish": 1.0, "line": .8, "nerve": .95},
	{"name": "M. Dravik", "trait": "late surge", "pace": 1.0, "climb": .95, "prone": .89, "standing": .84, "tempo": 2.3, "patience": .6, "start": .955, "finish": 1.06, "line": 1.6, "nerve": .8},
	{"name": "S. Halloren", "trait": "fast range routine", "pace": .985, "climb": 1.05, "prone": .87, "standing": .81, "tempo": 1.45, "patience": .5, "start": 1.0, "finish": 1.0, "line": -.6, "nerve": .6},
	{"name": "J. Pellowin", "trait": "fearless starter", "pace": 1.015, "climb": 1.0, "prone": .87, "standing": .8, "tempo": 1.95, "patience": .1, "start": 1.06, "finish": .95, "line": 2.8, "nerve": .5},
	{"name": "R. Stenmar", "trait": "strong climber", "pace": 1.0, "climb": .55, "prone": .86, "standing": .83, "tempo": 2.4, "patience": .4, "start": 1.0, "finish": 1.01, "line": 0.0, "nerve": .7},
	{"name": "A. Corvane", "trait": "no weak spots", "pace": 1.005, "climb": .95, "prone": .91, "standing": .87, "tempo": 2.1, "patience": .7, "start": 1.0, "finish": 1.01, "line": 1.9, "nerve": .75},
	{"name": "L. Briskow", "trait": "shaky last target", "pace": 1.01, "climb": .95, "prone": .92, "standing": .87, "tempo": 1.85, "patience": .6, "start": 1.0, "finish": 1.0, "line": -1.4, "nerve": .05},
	{"name": "E. Tamsley", "trait": "standing specialist", "pace": .99, "climb": 1.0, "prone": .84, "standing": .94, "tempo": 2.2, "patience": .8, "start": .98, "finish": 1.02, "line": 1.2, "nerve": .85},
	{"name": "N. Quillard", "trait": "drafts, then attacks", "pace": 1.02, "climb": 1.0, "prone": .86, "standing": .8, "tempo": 2.25, "patience": .5, "start": .97, "finish": 1.04, "line": .3, "nerve": .65},
]


static func pick(race_seed: int, count: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = race_seed
	var names := []
	for athlete: Dictionary in ROSTER:
		names.insert(rng.randi_range(0,names.size()),athlete.name)
	return names.slice(0,count)


static func named(title: String) -> Dictionary:
	for athlete: Dictionary in ROSTER:
		if athlete.name == title:
			return athlete
	return ROSTER[0]


## Names arrive over the network. Keep what a label can show.
static func clean(title: Variant, fallback: String) -> String:
	if not title is String:
		return fallback
	var result := ""
	for letter: String in (title as String).left(64):
		if letter in " .-'" or letter.is_valid_int() or letter.to_upper() != letter.to_lower():
			result += letter
	result = result.strip_edges().left(NAME_LENGTH)
	return fallback if result.is_empty() else result
