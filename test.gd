extends SceneTree
const Rules = preload("res://match.gd")
func position(pieces):
	var g = Rules.new()
	g.cells.fill(0)
	for i in pieces:
		g.cells[i] = pieces[i]
	return g

func rules():
	var g = Rules.new()
	for side in [1,-1]:
		for rank in range(1,13):
			assert(g.cells.count(side*rank)==Rules.COUNTS[rank])
	for i in 100:
		assert(signi(g.cells[i])==( -1 if i<40 else (1 if i>=60 else 0)))
	assert(not g.play(30,40))
	g = position({90:2,0:-12,99:12,98:11})
	assert(g.targets(98).is_empty() and g.targets(99).is_empty())
	assert(g.play(90,0) and g.winner==1 and not g.play(0,10))
	g = position({92:2,97:-1,99:-8,91:3})
	assert(62 in g.targets(92) and 32 not in g.targets(92))
	assert(90 not in g.targets(92) and 98 not in g.targets(92))
	assert(g.play(92,97) and g.cells[97]==2)
	g = position({9:4,99:-2})
	assert(10 not in g.targets(9) and 18 not in g.targets(9))
	assert(g.play(9,8) and g.play(99,49) and g.revealed.has(49))
	for a in range(1,11):
		for b in range(1,13):
			g = position({40:a,41:-b,99:-4,88:4})
			var expected = a if a>b else (-b if b>a else 0)
			if b==12 or (a==3 and b==11) or (a==1 and b==10):
				expected = a
			assert(g.play(40,41) and g.cells[41]==expected and g.cells[40]==0)
			assert(g.winner==(1 if b==12 else 0))
	g = position({99:4,0:-8,1:-11,10:-11,20:-12})
	assert(g.play(99,98) and g.winner==1)
	g = position({90:5,9:-6,80:7})
	for n in 3:
		assert(g.play(90+n%2,91-n%2))
		assert(g.play(9-n%2,8+n%2))
	assert(not g.play(91,90) and g.play(80,70))
	assert(not g.play(8,9) and g.play(8,18))
	assert(g.play(91,90))
	g = position({60:6,40:-5})
	assert(g.play(60,50) and g.play(40,30))
	assert(g.play(50,40) and g.play(30,20))
	assert(not g.play(40,30) and g.play(40,41))
	print("Classic rules passed")

func _initialize():
	rules()
	seed(543)
	for n in 30:
		var g = Rules.new()
		assert(g.options().size()>0)
		for step in 2000:
			var m = g.choose()
			assert(g.play(m.x,m.y))
			if g.winner:
				break
		assert(g.winner)
	print("30 matches completed")
	var scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	call_deferred("run",scene)

func click(scene,p):
	var event = InputEventMouseButton.new()
	event.button_index = 1
	event.pressed = true
	event.position = scene.to_global(p)
	scene._input(event)

func run(scene):
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/sg-setup.png")
	click(scene,scene.cell(98).get_center())
	click(scene,scene.cell(97).get_center())
	assert(scene.selected==-1)
	click(scene,scene.START.get_center())
	var m = scene.game.options()[0]
	for i in [m.x,m.y]:
		click(scene,scene.cell(i).get_center())
	assert(scene.moving and scene.game.moves==1)
	scene.panel = "Settings"
	await create_timer(0.15).timeout
	assert(scene.move_time==0.0)
	scene.panel = ""
	while scene.move_time<scene.THINK+scene.FOCUS+scene.travel*0.45:
		await process_frame
	assert(scene.game.moves==1)
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/sg-motion.png")
	while scene.moving:
		await process_frame
	assert(scene.game.moves==2)
	click(scene,scene.cell(scene.game.options()[0].x).get_center())
	for step in 60:
		if scene.game.winner or scene.game.history.size()>=3:
			break
		var move = scene.game.choose()
		assert(scene.game.play(move.x,move.y))
		scene.last = [-1,-1]
	assert(scene.game.history.size()>=1)
	if scene.game.turn<0 and not scene.game.winner:
		var move = scene.game.choose()
		scene.game.play(move.x,move.y)
	if not scene.game.winner:
		scene.selected = -1
		scene.selected = scene.game.options()[0].x
	scene.queue_redraw()
	print("UI passed")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/sg-preview.png")
	scene.reset_game()
	scene.setup = false
	scene.game = position({60:1,50:-10,0:-6,99:5})
	click(scene,scene.cell(60).get_center())
	click(scene,scene.cell(50).get_center())
	assert(scene.battle_left==1.0)
	click(scene,scene.SETTINGS.get_center())
	assert(scene.panel=="")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/sg-battle-result.png")
	await create_timer(0.7).timeout
	assert(scene.battle_left>0 and scene.move_time==0 and scene.clocks==[0.0,0.0])
	await create_timer(0.5).timeout
	assert(scene.battle_left==0 and scene.move_time>0)
	scene.battle_left = 1.0
	var escape = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	scene._input(escape)
	assert(scene.battle_left==0)
	assert(scene.game.revealed.has(50))
	assert(scene.game.play(0,1) and scene.game.play(50,60))
	assert(scene.game.revealed.has(60) and not scene.game.revealed.has(50))
	scene.moving = false
	scene.last = [-1,-1]
	scene.queue_redraw()
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/sg-revealed.png")
	print("Battle modal, Escape and revealed unit tracking passed")
	scene.reset_game()
	scene.setup = false
	scene.game.cells[60] = 2
	scene.game.cells[30] = -12
	click(scene,scene.cell(60).get_center())
	click(scene,scene.cell(30).get_center())
	assert(scene.game.winner==1 and not scene.victory_visible())
	await create_timer(1.7).timeout
	assert(scene.victory_visible())
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/sg-victory.png")
	click(scene,scene.REVIEW.get_center())
	assert(scene.reviewing and scene.game.winner==1)
	click(scene,scene.START.get_center())
	assert(scene.setup and not scene.reviewing)
	scene.game.winner = 1
	scene.victory_time = 1
	click(scene,scene.AGAIN.get_center())
	assert(scene.setup and not scene.game.winner)
	print("Victory passed")
	quit()
