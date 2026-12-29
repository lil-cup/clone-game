extends SceneTree
var cues: Array = []
func _initialize():
	run.call_deferred()

func run():
	var b=load("res://tools/egg_lab/lab.tscn").instantiate()
	root.add_child(b)
	b.set_process(false)
	b.sfx=false
	b.sound_cue.connect(func(kind,t): cues.append([kind,t]))
	for n in [2,4,6,8]:
		b.reset(n,false)
		assert(b.footprints.size()==(n+4)*4)
		for cell in b.footprints:
			assert(not b.cells.has(cell))
			assert(b.blocked(cell))
		assert(not b.won())
		var start_count=b.cells.size()
		b.clear_mosaic()
		b.advance(1.)
		assert(b.cells.is_empty() and not b.won())
		assert(not b.strike(0,"W"))
		assert(not b.strike(-1,"R"))
		var t=1.
		for i in b.shells.size():
			var e=b.shells[i]
			var left=b.eggs_left()
			assert(b.strike(i,e.key))
			b.advance(t+.07)
			assert(e.scar[0].visible and not e.scar[5].visible)
			b.advance(t+.35)
			assert(e.scar[5].visible and not b.won() and left==b.eggs_left())
			assert(b.strike(i,e.key))
			assert(e.parts.size()==10 and not e.node.visible)
			assert(not b.strike(i,e.key))
			assert(b.won()==(i==n+3))
			if i==0:assert(b.blocked(b.trays[0].area.position))
			if i==n-1:
				assert(not b.blocked(b.trays[0].area.position) and b.blocked(b.trays[1].area.position))
			t+=1.3
			b.advance(t)
			assert(e.parts.is_empty())
		assert(b.won() and not b.trays[0].base.visible and not b.trays[1].base.visible)
		b.reset(n,false)
		for i in b.shells.size():
			assert(b.strike(i,b.shells[i].key))
			b.advance(b.clock+.35)
			assert(b.strike(i,b.shells[i].key))
		assert(not b.won() and not b.cells.is_empty())
		b.clear_mosaic()
		b.advance(b.clock+1)
		assert(b.won())
		b.reset(n,true)
		cues.clear()
		for f in range(1200):
			b.advance(f/30.)
			if b.won():break
		assert(b.won() and cues.size()==2*(n+4))
		for i in cues.size():assert(cues[i][0]==("crack" if i%2==0 else "break"))
		print("PASS ",n," + 4, cubes=",start_count," events=",cues.size()," win=",b.clock)
		await process_frame
	print("ALL PASS")
	quit()
