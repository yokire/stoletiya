extends SceneTree
func _init() -> void:
	var w := WorldGen.new().generate(4242, "medium")
	var g := Game.new(w, 1200)
	g.sim.init_state()
	g.player = -1
	var t := Time.get_ticks_msec()
	var sieges_seen := 0
	for y in 12:
		for h in 12 * 30 * 24:
			g._advance_hour()
			if h % 240 == 0:
				sieges_seen = maxi(sieges_seen, w["sieges"].size())
	var alive := 0
	for n in w["nations"]:
		if n.alive: alive += 1
	var kinds := {}
	for a in w["armies"]:
		for k in a.regs:
			kinds[k] = kinds.get(k, 0) + a.regs[k]
	var hired := 0
	for m in w["mercs"]:
		if m.employer >= 0: hired += 1
	var levies := 0
	for a in w["armies"]:
		if a.levy >= 0: levies += 1
	var castles := 0
	for p in w["provinces"]:
		if p.get("castle", 0) > 0: castles += 1
	print("12y ms=", Time.get_ticks_msec() - t, " alive=", alive, " armies=", w["armies"].size(), " wars=", w["wars"].size(), " max sieges=", sieges_seen, " reports=", w["reports"].size(), " gens=", w["generals"].size(), " mercs hired=", hired, " levies=", levies, " castles=", castles)
	print("troops in field: ", kinds)
	var cnt := {"war": 0, "siege": 0, "peace": 0, "battle": 0, "storm": 0, "surr": 0}
	for l in w["log"]:
		if "Новая война" in l.text: cnt.war += 1
		if "осаждает" in l.text: cnt.siege += 1
		if "заключили мир" in l.text: cnt.peace += 1
		if "Битва" in l.text: cnt.battle += 1
		if "штурмом" in l.text: cnt.storm += 1
		if "сдаётся" in l.text: cnt.surr += 1
	print("log counts: ", cnt, " log total=", w["log_total"])
	var maxlvl := 0
	for gg in w["generals"]:
		maxlvl = maxi(maxlvl, gg.level)
	print("best general level=", maxlvl)
	if w["reports"].size() > 0:
		var r: Dictionary = w["reports"][-1]
		print("last report: ", r.type, " ", r.place, " weather=", r.weather, " ", r.sides[0].start, "->-", r.sides[0].lost, " vs ", r.sides[1].start, "->-", r.sides[1].lost, " ", r.outcome)
	var js := JSON.stringify(g.sim.to_save())
	var w2 := WorldGen.new().generate(4242, "medium")
	var g2 := Game.new(w2, 1200)
	g2.sim.init_state()
	g2.sim.apply_save(JSON.parse_string(js))
	for h in 24 * 60:
		g2._advance_hour()
	print("save KB=", js.length() / 1024, " reload+2 months ok, armies=", w2["armies"].size())
	quit()
