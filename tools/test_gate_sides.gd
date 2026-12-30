extends "res://tools/measure_scene.gd"

const Maps=preload("res://scripts/campaign_maps.gd")
const Need=preload("res://tools/path_queues.gd")
const Verify=preload("res://tools/campaign_queues.gd")
const STAGES=[55,58,64,68,75,80,84,92,96,121,125,130,133,136]
const VIEWPORTS=[Vector2i(320,568),Vector2i(1280,720),Vector2i(405,820)]
var lessons:=0
var scene_count:=0

func lesson(game:Game)->bool:
 var guide:=game.tutorial
 assert(guide and guide.intro_key=="guide_gates" and guide.step==Tutorial.Step.INTRO)
 for viewport in VIEWPORTS:
  root.size=viewport
  for i in 8:await process_frame
  assert(paused and guide.owns_pause and guide.focus.has_area(), "Область ворот пуста")
  var bubble:=guide.bubble.get_rect()
  assert(guide.bubble.position.y>game.header.get_global_rect().end.y)
  assert(guide.bubble.get_rect().end.y<game.booster_bar.global_position.y)
  assert(not guide.focus.intersects(bubble),str([viewport,guide.focus,bubble]))
  for lane in game.level.size:
   if game.level.barrier_blocks(0,lane):
    assert(guide.focus.has_point(game.camera.unproject_position(game.grid.cell_to_world(Vector2i(game.level.size,lane)))))
 guide.advance()
 for i in 6:await process_frame
 assert(guide.step==Tutorial.Step.PRACTICE and guide.target and guide.target.color=="B" and guide.hit_area.visible)
 assert(paused and not guide.focus.intersects(guide.bubble.get_rect()))
 for down in [true,false]:
  var event:=InputEventMouseButton.new()
  event.position=guide.focus.get_center()
  event.button_index=MOUSE_BUTTON_LEFT
  event.pressed=down
  root.push_input(event,true)
 assert(not paused and Progress.read("guide_gates")==1 and game.on_belt_count()==1)
 lessons+=1
 return true

func probe(n:int,i:int)->bool:
 Progress.test_config=ConfigFile.new()
 Progress.write("campaign_layout_%d"%(n-1),i)
 for kind in BoosterBar.KINDS: Progress.take_booster_gift(kind.id)
 Game.level_index=n-1
 change_scene_to_file("res://scenes/game.tscn")
 await scene_changed
 for f in 7:await process_frame
 var game:Game=current_scene
 var board:=game.level
 assert(board.index==n-1 and board.gates.is_empty() and board.campaign_layouts.size()==4)
 assert(game.grid.barriers and game.grid.counters.is_empty())
 var cols:Array[Array]=[]
 cols.assign(board.campaign_layouts[i].columns)
 var totals:={}
 for col in cols.size():
  assert(cols[col].size()==game.columns[col].size())
  for j in cols[col].size():
   var pawn:Shooter=game.columns[col][j]
   var cell:Dictionary=cols[col][j]
   assert(cell.color==pawn.color and cell.ammo==pawn.ammo)
   totals[pawn.color]=totals.get(pawn.color,0)+pawn.ammo
 assert(Need.demand(board)==totals)
 assert(Verify.new().solved(board,cols,board.campaign_layouts[i].proof))
 var initial:=board.barrier_lengths.duplicate()
 var seen:=[0,0,0,0]
 var previous:={}
 if n==55:
  if not await lesson(game):return false
 else:
  assert(not paused)
 for frame in 18000:
  if n!=55 and frame%27==0:
   choose(game,Level.SLOTS-game.free_reserve_slots(),false)
  await process_frame
  assert(game.blocks_remaining==board.blocks_left())
  var active:={}
  for shot in game.flying_bullets:
   if shot.impact==Level.Hit.BARRIER:
    var side:int=shot.cell.x-board.size
    assert(side>=0 and side<4 and initial[side]>0)
    assert(shot.color==Level.COLORS[board.barrier_keys[side]])
    if not previous.has(shot) or previous[shot]>=shot.age:seen[side]+=1
    active[shot]=shot.age
  previous=active
  if board.barrier_lengths.max()==0 or game.finished:break
 for f in 50:await process_frame
 var hits:=0
 for side in 4:
  if initial[side]==0:continue
  var edge:String=Level.BARRIER_SIDES[side]
  assert(board.barrier_lengths[side]==0 and game.grid.barriers.remaining(edge)==0,str([n,i,side,board.barrier_lengths]))
  assert(not game.grid.barriers.get_gate(edge).visible)
  assert(seen[side]==initial[side],str([n,i,side,seen,initial]))
  hits+=initial[side]
 assert(seen==initial)
 print("Карта ",n,"/",i+1," попаданий по воротам ",seen,"/",hits)
 scene_count+=1
 return true

func run()->void:
 var maps:=Maps.new()
 var layouts:=0
 for n in range(1,201):
  var board:=maps.open_playable(n)
  assert(board!=null,str(n))
  layouts+=board.campaign_layouts.size()
 assert(layouts==791)
 print("Проверены подписи 200 карт, ",layouts," вариантов")
 for n in STAGES:
  for i in 4:
   if not await probe(n,i):
    quit(1)
    return
 assert(lessons==4 and scene_count==STAGES.size()*4)
 root.get_node("Soundtrack").stop()
 unload_current_scene()
 for f in 12:
  OS.delay_msec(15)
  await process_frame
 print("PASS расстановок с воротами ",scene_count,", 4 урока, 200 карт и 791 вариант")
 quit()
