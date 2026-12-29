extends SceneTree

var cues: Array = []

func _initialize():
	run.call_deferred()

func visible_count(e: Dictionary) -> int:
	return e.scar.filter(func(part): return part.visible).size()

func run():
	var b = load("res://tools/egg_lab/lab.tscn").instantiate()
	root.add_child(b)
	b.set_process(false)
	b.sfx = false
	b.sound_cue.connect(func(kind,t,db): cues.append([kind,t,db]))
	for n in [2,4,6,8]:
		b.reset(n,false)
		cues.clear()
		assert(b.footprints.size() == (n+4)*4)
		for cell in b.footprints:
			assert(not b.cells.has(cell) and b.blocked(cell))
		assert(not b.won())
		var start_count = b.cells.size()
		b.clear_mosaic()
		b.advance(1.)
		assert(b.cells.is_empty() and not b.won())
		assert(not b.strike(0,"W") and not b.strike(-1,"R"))
		assert(cues.is_empty())
		var expected := []
		var strengths := {}
		for i in b.shells.size():
			var e = b.shells[i]
			var left = b.eggs_left()
			var count: int = e.strength
			assert(count in [2,3,4] and count == e.hits)
			strengths[count] = true
			assert(visible_count(e) == 0)
			var steps := {2:[6], 3:[3,6], 4:[2,4,6]}
			var previous := 0
			var volume := -100.0
			for hit in count-1:
				var now: float = b.clock
				assert(b.strike(i,e.key))
				assert(not b.strike(i,e.key))
				expected.append("crack")
				assert(e.hits == count-hit-1 and e.node.visible and e.parts.is_empty())
				assert(cues.back()[0] == "crack" and cues.back()[2] > volume)
				volume = cues.back()[2]
				b.advance(now+.01)
				assert(visible_count(e)==previous+1)
				for k in previous:assert(e.scar[k].visible)
				b.advance(now+.35)
				previous = steps[count][hit]
				assert(visible_count(e)==previous and not b.won())
				assert(b.eggs_left() == left and b.blocked(e.tray.area.position))
				assert(not b.strike(i,"W") and e.hits == count-hit-1)
			assert(b.strike(i,e.key))
			expected.append("break")
			assert(cues.back()[0] == "break" and cues.size() == expected.size())
			assert(e.parts.size()==10 and not e.node.visible and e.hits==0)
			assert(b.eggs_left() == left-1 and not b.strike(i,e.key))
			assert(b.won() == (i==n+3))
			if i==0:assert(b.blocked(b.trays[0].area.position))
			if i==n-1:
				assert(not b.blocked(b.trays[0].area.position) and b.blocked(b.trays[1].area.position))
			b.advance(b.clock+.90)
			assert(e.parts.is_empty())
		assert(strengths.size()==3 and b.won())
		assert(not b.trays[0].base.visible and not b.trays[1].base.visible)
		# Сначала все яйца, затем мозаика. Удары идут попеременно по разным лункам.
		b.reset(n,false)
		for hit in 4:
			for i in b.shells.size():
				var e = b.shells[i]
				if e.hits>0:assert(b.strike(i,e.key))
			b.advance(b.clock+.35)
		assert(b.eggs_left()==0 and not b.won() and not b.cells.is_empty())
		b.clear_mosaic()
		b.advance(b.clock+1)
		assert(b.won())
		# Проверяем звук каждого события при плавном показе и пропусках кадров.
		for fps in [30,1]:
			b.reset(n,true)
			cues.clear()
			for f in range(40*fps):
				b.advance(float(f)/fps)
				if b.won():break
			assert(b.won() and cues.map(func(c):return c[0])==expected)
			assert(expected.count("break")==n+4)
			print("PASS ",n," + 4, cubes=",start_count," fps=",fps," hits=",cues.size()," win=",b.clock)
			await process_frame
	print("ALL PASS")
	quit()
