extends RefCounted
## Finish board: ranking on the left, where the time went on the right.
const Kit = preload("res://scripts/ui_kit.gd")
const SIZE := Vector2(1180,760)
const PARTS := [["ski","SKI",Kit.ICE],["range","RANGE",Kit.MINT],["penalty","PENALTY",Kit.ORANGE]]
const SPLIT_X := 560.0
var kit: Kit


func paint(c: Dictionary) -> void:
	kit.slab(Rect2(Vector2.ZERO,SIZE),Kit.NAVY,30)
	_header(c)
	var standings: Array = c.get("results_rows",[])
	_heading("STANDINGS",36,150)
	var count := standings.size()
	if standings.is_empty():
		count = _plain(str(c.get("results","")))
	else:
		for i in mini(6,standings.size()):
			_racer(standings[i],168.0+74*i)
	if count < 4:
		_versus(c)
	_splits(c.get("rows",[]))
	kit.bar(36,634,1108,2,Kit.LINE)
	_totals(c)


func _header(c: Dictionary) -> void:
	var medal: String = c.get("medal","")
	var record: bool = c.get("title","") == "PERSONAL BEST"
	var color: Color = Kit.MEDALS.get(medal,Kit.MINT)
	kit.bar(0,0,SIZE.x-30,110,Color("173f5e"))
	kit.quad(Vector2(SIZE.x-30,0),Vector2(SIZE.x,30),Vector2(SIZE.x,110),Vector2(SIZE.x-30,110),Color("173f5e"))
	kit.quad(Vector2.ZERO,Vector2(144,0),Vector2(110,110),Vector2(0,110),color)
	kit.icon("medal" if medal != "" else "flag",62,55,34,Kit.INK)
	var title: String = c.get("title","FINISH")
	var time: float = c.get("time",0)
	var previous: float = c.get("previous_best",0)
	var note := ""
	if record:
		note = "NEW RECORD"
		if previous > 0 and time > 0:
			note = kit.gap(previous-time)+" faster"
	elif previous > 0 and time > 0:
		note = kit.gap(time-previous)+" off your best"
	if medal != "":
		note = medal.to_upper()+" MEDAL"+("  ·  "+note if note != "" else "")
	kit.left(title,172,56 if note != "" else 72,46,Kit.WHITE,kit.italic)
	kit.left(note,172,94,28,color)
	if time > 0:
		kit.right(kit.clock(time),1140,80,74)
	else:
		kit.right(str(c.get("caption","")),1140,70,kit.fit(str(c.get("caption","")),480,38))


func _heading(words: String, x: float, y: float) -> void:
	kit.left(words,x,y,25,Kit.MINT)


func _racer(row: Dictionary, y: float) -> void:
	var rank: int = row.get("rank",0)
	var own: bool = row.get("local",false)
	var time: float = row.get("time",0)
	var h := 66.0
	kit.slab(Rect2(36,y,484,h),Kit.LIFT if own else Color("183954"),10)
	if own:
		kit.outline(Rect2(36,y,484,h),Kit.MINT,3,10)
	var middle := y+h*.5
	var podium: Color = [Kit.GOLD,Kit.SILVER,Kit.BRONZE][rank-1] if rank in [1,2,3] and time > 0 else Color("2e5676")
	kit.dot(76,middle,22,podium)
	kit.center(str(rank) if rank else "–",76,middle+30*Kit.CAP,30,Kit.INK if podium != Color("2e5676") else Kit.WHITE)
	kit.bar(112,y+14,8,h-28,row.get("color",Kit.PALE).lightened(.15))
	var who := str(row.get("name",""))
	var gap: float = row.get("gap",0)
	var reserved := 26 if time <= 0 or gap > 0 else 34
	var space := 356-kit.width("On course" if time <= 0 else kit.clock(time),reserved)
	kit.left(kit.shorten(who,space,32),134,middle+32*Kit.CAP,32,Kit.WHITE if own else Kit.PALE)
	if time <= 0:
		kit.right("On course",506,middle+26*Kit.CAP,26,Kit.PALE,kit.regular)
		return
	if gap > 0:
		kit.right(kit.clock(time),506,y+31,26,Kit.PALE)
		kit.right("+"+kit.gap(gap),506,y+58,26)
	else:
		kit.right(kit.clock(time),506,middle+34*Kit.CAP,34)


## With few racers there is room to compare this run with the record.
func _versus(c: Dictionary) -> void:
	var time: float = c.get("time",0)
	var previous: float = c.get("previous_best",0)
	if time <= 0 or previous <= 0:
		return
	_heading("AGAINST YOUR BEST",36,446)
	var longest := maxf(time,previous)
	for i in 2:
		var y := 468.0+66*i
		var value := time if i == 0 else previous
		kit.left(["THIS RUN","BEST"][i],36,y+22,24,Kit.PALE)
		kit.right(kit.clock(value),520,y+24,30,Kit.WHITE if i == 0 else Kit.PALE)
		kit.bar(36,y+34,484*value/longest,12,Kit.MINT if (value <= previous and i == 0) else (Kit.ORANGE if i == 0 else Kit.LINE))


func _plain(words: String) -> int:
	var lines := words.split("\n",false)
	for i in mini(6,lines.size()):
		kit.slab(Rect2(36,168+74*i,484,66),Color("183954"),10)
		var text := lines[i].replace("   ","  ")
		kit.left(text,56,201+74*i+30*Kit.CAP,kit.fit(text,440,30))
	return lines.size()


func _splits(rows: Array) -> void:
	_heading("LAP SPLITS",SPLIT_X,150)
	var x := 1140.0
	for i in range(2,-1,-1):
		kit.right(PARTS[i][1],x,150,24,Kit.PALE)
		x -= kit.width(PARTS[i][1],24)+12
		kit.dot(x,141,8,PARTS[i][2])
		x -= 28
	if rows.is_empty():
		kit.left("No laps completed",SPLIT_X,210,28,Kit.PALE,kit.regular)
		return
	var longest := 1.0
	var totals := {"ski": 0.0,"range": 0.0,"penalty": 0.0}
	for row: Dictionary in rows:
		longest = maxf(longest,row.ski+row.range+row.penalty)
		for part: Array in PARTS:
			totals[part[0]] += row[part[0]]
	var pitch := minf(140,392.0/rows.size())
	# Five laps have to move closer together.
	var tight := pitch < 90
	for i in mini(5,rows.size()):
		var row: Dictionary = rows[i]
		var y := 168.0+pitch*i
		kit.left("LAP",SPLIT_X,y+(22 if tight else 30),22,Kit.PALE)
		kit.left(str(i+1),SPLIT_X,y+(58 if tight else 76),38 if tight else 46,Kit.WHITE,kit.italic)
		_columns(row,y+(22 if tight else 32),24 if tight else 30)
		_track(row,y+(30 if tight else 46),longest)
		if row.hits < 0:
			kit.left("FINAL LAP",638,y+(63 if tight else 85),22,Kit.PALE)
		for target in (5 if row.hits >= 0 else 0):
			var p := Vector2(650+24*target,y+(56 if tight else 77))
			if target < int(row.hits):
				kit.dot(p.x,p.y,8,Kit.MINT)
			else:
				kit.ring(p.x,p.y,7,Kit.ORANGE,3)
		kit.right(kit.clock(row.ski+row.range+row.penalty),1140,y+(64 if tight else 89),24 if tight else 28,Kit.WHITE)
	if rows.size() > 1:
		kit.bar(SPLIT_X,566,580,2,Kit.LINE)
		kit.left("TOTAL",SPLIT_X,611,26,Kit.MINT)
		_columns(totals,611,32)


func _columns(row: Dictionary, y: float, size: int) -> void:
	for i in 3:
		kit.right("%.1f" % row[PARTS[i][0]],[820.0,980.0,1140.0][i],y,size,PARTS[i][2])


func _track(row: Dictionary, y: float, longest: float) -> void:
	var x := 638.0
	for part: Array in PARTS:
		var w := 502*maxf(0,row[part[0]])/longest
		if w > 2:
			kit.bar(x,y,w-2,14,part[2])
		x += w


func _totals(c: Dictionary) -> void:
	var tiles := []
	if c.has("hits"):
		tiles = [["HITS","%d / %d" % [c.hits,c.get("shots",0)]],["STREAK",str(c.get("streak",0))],["TOP SPEED","%.1f m/s" % c.get("top_speed",0)],
			["PEAK PULSE","%.0f bpm" % c.get("peak_bpm",0)],["STROKES",str(c.get("strokes",0))]]
		var x := 36.0
		for tile: Array in tiles:
			kit.left(tile[0],x,671,22,Kit.PALE)
			kit.left(tile[1],x,714,34)
			x += maxf(kit.width(tile[0],22),kit.width(tile[1],34))+44
	else:
		kit.left(str(c.get("details","")),36,694,kit.fit(str(c.get("details","")),800,28),Kit.PALE)
	var prompt := str(c.get("prompt",""))
	if prompt != "":
		var w := kit.width(prompt,30)+44
		kit.slab(Rect2(1144-w,664,w,58),Kit.LIFT,10)
		kit.center(prompt,1144-w*.5,693+30*Kit.CAP,30,Kit.WHITE)
