extends Node2D
const Rules = preload("res://match.gd")
const RED = preload("res://art/red-portraits.png")
const BLUE = preload("res://art/blue-portraits-v2.png")
const UI = preload("res://art/interface.png")
const GOLD = Color("ffdfa0")
const X = [419,506,593,678,764,849,935,1021,1107,1193,1278]
const Y = [49,136,224,310,395,480,563,643,722,802,888]
const STONES = [0,5,12,17,23,26,29,30,32,35,37,44,45,49,54,55]
const START = Rect2(53,794,318,64)
const SETTINGS = Rect2(1346,736,288,58)
const RESIGN = Rect2(1346,807,288,58)
var game = Rules.new()
var selected = -1
var setup = true
var last = [-1,-1]
var font = SystemFont.new()
var clocks = [0.0,0.0]
var panel = ""
var ranks = true
var notice = ""
var pulse = 0.0

var restore_fullscreen = false
const CLOSE = Vector2(39,35)
const MINIMIZE = Vector2(94,35)

func _ready():
	get_viewport().size_changed.connect(layout)
	get_window().focus_entered.connect(restore)
	layout()
	font.font_names = PackedStringArray(["Georgia","Times New Roman"])
	queue_redraw()

func layout():
	position = (get_viewport_rect().size-Vector2(1670,941))*0.5
	queue_redraw()

func restore():
	if restore_fullscreen:
		restore_fullscreen = false
		get_window().mode = Window.MODE_FULLSCREEN

func minimize():
	var win = get_window()
	if OS.get_name()=="macOS" and win.mode==Window.MODE_FULLSCREEN:
		win.mode = Window.MODE_WINDOWED
		await get_tree().create_timer(0.7).timeout
	restore_fullscreen = true
	win.mode = Window.MODE_MINIMIZED

func _process(dt):
	pulse += dt
	if not setup and not game.winner and not panel:
		var k = 1 if game.turn==1 else 0
		clocks[k] += dt
	if int(pulse*5)!=int((pulse-dt)*5):
		queue_redraw()

func label(s,x,y,w,size=22,color=GOLD):
	draw_string(font,Vector2(x,y),str(s),HORIZONTAL_ALIGNMENT_CENTER,w,size,color)

func box(rect,color,radius=8):
	var style = StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	draw_style_box(style,rect)

func cell(i):
	var a = i%10
	var b = i/10
	return Rect2(X[a],Y[b],X[a+1]-X[a],Y[b+1]-Y[b])

func region(r):
	draw_texture_rect_region(UI,r,r)

func tile(center,v,size,hidden=false):
	var rect = Rect2(center-Vector2.ONE*size/2,Vector2.ONE*size)
	box(rect.grow(1),Color("66000000"),size*0.21)
	if hidden:
		draw_texture_rect_region(UI,rect,Rect2(514,58,70,70))
		return
	var k = 10-abs(v) if abs(v)<=10 else abs(v)-1
	draw_texture_rect_region(RED if v>0 else BLUE,rect,Rect2(k%4*362,k/4*362,362,362))
	if ranks and abs(v)<=10:
		var p = rect.end-Vector2.ONE*size*0.18
		draw_circle(p,size*0.19,GOLD,true,-1,true)
		draw_circle(p,size*0.17,Color("14100a"),true,-1,true)
		label(abs(v),p.x-16,p.y+size*0.09,32,int(size*0.26))

func board():
	var legal = game.targets(selected) if selected>=0 and not setup else []
	for i in 100:
		var r = cell(i)
		if i in Rules.WATER:
			region(r)
			continue
		var stone = cell(STONES[(i*7+i/10)%STONES.size()])
		draw_texture_rect_region(UI,r,stone)
		if i in last:
			draw_rect(r.grow(-3),Color("58809c"),false,3)
		var p = r.get_center()
		var v = game.cells[i]
		if v:
			var hidden = v<0 and not game.revealed.has(i)
			tile(p,v,68 if hidden else min(r.size.y-3,80),hidden)
		if selected==i or i in legal:
			var shade = Color("ffac00")
			var edge = Color("fff09c")
			if selected==i:
				shade = Color("35e2c2")
				edge = Color("8affeb")
			elif v:
				shade = Color("ef492e")
				edge = Color("ff8661")
			draw_rect(r.grow(-1),Color(shade,0.08 if v else 0.23))
			draw_rect(r.grow(-2),Color(edge,0.72 if v else 0.55),false,1.6)

func records():
	box(Rect2(1349,131,280,239),Color("0c1a17"),15)
	box(Rect2(1341,469,296,167),Color("0b1916"),13)
	for n in [1,2]:
		draw_line(Vector2(1349,130+n*80),Vector2(1629,130+n*80),Color("534c36"))
	var lost = [{},{}]
	for n in game.history.size():
		var h = game.history[n]
		if n<3:
			var y = 170+n*80
			tile(Vector2(1411,y),h[0],68)
			tile(Vector2(1564,y),h[1],68)
			draw_texture_rect_region(UI,Rect2(1459,y-29,60,58),Rect2(1459,141,60,58))
		for v in [h[0],h[1]]:
			if h[2]!=v:
				var counts = lost[0 if v>0 else 1]
				counts[v] = counts.get(v,0)+1
	if not game.history:
		label("No battles yet",1349,258,280,22)
	for side in 2:
		var row = lost[side]
		var y = 512+side*79
		if row.is_empty():
			label("—",1341,y+6,296)
		var keys = row.keys()
		keys.sort()
		var columns = min(6,keys.size())
		var size = 38 if keys.size()>6 else min(70,280/max(1,columns))
		for n in keys.size():
			var v = keys[n]
			var p = Vector2(1489+(n%columns-(columns-1)*0.5)*(280.0/columns),y)
			if keys.size()>6:
				p.y += 39*(n/columns)-19
			tile(p,v,size-2)
			if row[v]>1:
				var pos = p+Vector2(-1,-1)*(size*0.32)
				draw_circle(pos,10,Color("152321"))
				label(row[v],pos.x-10,pos.y+6,20,16)

# Expand only the foliage and felt outside the frame. Board coordinates stay fixed.
func draw_surround():
	var xs = [0,30,419,1278,1646,1670]
	var ys = [0,26,49,888,916,941]
	for x in 5:
		for y in 5:
			if x==2 and y==2:
				continue
			var src = Rect2(xs[x],ys[y],xs[x+1]-xs[x],ys[y+1]-ys[y])
			var dst = src.grow_individual(position.x if x==0 else 0.0,
				position.y if y==0 else 0.0,position.x if x==4 else 0.0,
				position.y if y==4 else 0.0)
			draw_texture_rect_region(UI,dst,src)

func window_button(point):
	var p = point-position
	var hover = get_viewport().get_mouse_position().distance_to(point)<24
	# Reuse both ends of the Settings bezel, including its embossed edge.
	var tint = Color.WHITE if not hover else Color(1.3,1.22,1.1)
	for side in [-1,1]:
		var points = PackedVector2Array()
		var uv = PackedVector2Array()
		for n in range(-11,12):
			var angle = n*PI/20
			var offset = Vector2(side*(10+12*cos(angle)),signi(n)*9+12*sin(angle))
			if abs(n)==11:
				offset = Vector2(0,signi(n)*21)
			points.append(p+offset)
			uv.append((Vector2(1374 if side<0 else 1605,764)+offset*1.25)/UI.get_size())
		draw_colored_polygon(points,tint,uv,UI)
	var arms = [Vector2(7.5,7.5),Vector2(7.5,-7.5)] if point==CLOSE else [Vector2(10,0)]
	var tones = [Color("99030000"),Color("513213"),Color("ffefb6"),Color("dbb577")]
	for layer in 4:
		var center = p+Vector2(0,[2.5,1.2,-0.75,0.2][layer])
		for arm in arms:
			draw_line(center-arm,center+arm,tones[layer]*tint,[6.0,5.4,4.7,4.0][layer],true)

var button_grain: Texture2D

func draw_button_grain():
	if not button_grain:
		var source = UI.get_image().get_region(Rect2i(108,804,213,43))
		var result = source.duplicate()
		for x in 213:
			var fade = smoothstep(0,17,x)*(1.0-smoothstep(197,212,x))
			for y in 43:
				var t = smoothstep(0,42,y)
				var wood = source.get_pixel(x,roundi(t*7)).lerp(source.get_pixel(x,34+roundi(t*8)),t)
				var alpha = fade*smoothstep(0,9,y)*(1.0-smoothstep(34,42,y))
				result.set_pixel(x,y,source.get_pixel(x,y).lerp(wood,alpha))
		button_grain = ImageTexture.create_from_image(result)
	draw_texture(button_grain,Vector2(108,804))

func _draw():
	draw_surround()
	board()
	records()
	for k in 2:
		var y = 466+208*k
		box(Rect2(221,y,141,44),Color("151711"))
		var t = floori(clocks[k])
		label("%02d:%02d" % [t/60,t%60],220,y+34,143,37,Color("ffe9c2"))
	if setup or game.winner or game.turn<0:
		# Extend the wood grain above and below the baked-in YOUR TURN lettering.
		draw_button_grain()
		var msg = "START BATTLE" if setup else "OPPONENT"
		if game.winner:
			msg = "VICTORY  ·  NEW" if game.winner==1 else "DEFEAT  ·  NEW"
		var size = 21 if game.winner else 23
		label(msg,79,835,266,size,Color("421e0a"))
		label(msg,79,833,266,size)
	if notice:
		label(notice,8,912,400,19)
	elif setup:
		label("Swap two pieces before battle",10,912,396,21)
	if panel:
		draw_rect(Rect2(-position,get_viewport_rect().size),Color(0,0,0,0.6))
		box(Rect2(566,302,560,336),GOLD,20)
		box(Rect2(568,304,556,332),Color("102521"),18)
		label(panel,566,365,560,32)
		for n in 3:
			var items = ["Show ranks   "+("ON" if ranks else "OFF"),"Shuffle" if setup else "New game","Close"]
			if panel=="Resign?":
				items = ["Resign","Cancel",""]
			elif n==0:
				label("Capture the flag or block every move",566,400,560,18)
			if items[n]:
				box(Rect2(636,415+n*68,420,53),Color("31433a"))
				label(items[n],636,450+n*68,420)

	if OS.has_feature("pc"):
		window_button(CLOSE)
		window_button(MINIMIZE)

func reset_game():
	game = Rules.new()
	notice = ""
	setup = true
	selected = -1
	last = [-1,-1]
	clocks = [0.0,0.0]
	panel = ""

func _input(event):
	if event is InputEventMouseMotion and event.position.y<65:
		queue_redraw()
	if not (event is InputEventMouseButton and event.pressed and event.button_index==1):
		return
	if OS.has_feature("pc"):
		if event.position.distance_to(CLOSE)<24:
			get_tree().quit()
			return
		if event.position.distance_to(MINIMIZE)<24:
			minimize()
			return
	var pos = to_local(event.position)
	notice = ""
	queue_redraw()
	if panel:
		for n in 3:
			if Rect2(636,415+n*68,420,53).has_point(pos):
				if panel=="Resign?":
					if n==0:
						game.winner = -1
				elif n==0:
					ranks = not ranks
				elif n==1:
					reset_game()
		panel = ""
		return
	if SETTINGS.has_point(pos):
		panel = "Settings"
		return
	if RESIGN.has_point(pos) and not game.winner and not setup:
		panel = "Resign?"
		return
	if START.has_point(pos) and (setup or game.winner):
		if game.winner:
			reset_game()
		else:
			setup = false
			if game.options().is_empty():
				game.winner = -1
				notice = "No legal moves"
			selected = -1
		return
	if game.winner or game.turn<0:
		return
	var i = -1
	for j in 100:
		if cell(j).has_point(pos):
			i = j
			break
	if i<0:
		return
	if game.cells[i]>0:
		if setup and selected>=0:
			var a = game.cells[selected]
			game.cells[selected] = game.cells[i]
			game.cells[i] = a
			selected = -1
		else:
			selected = i if selected!=i else -1
	elif selected>=0 and not setup:
		if i not in game.targets(selected):
			notice = game.restriction(selected,i) if i in game.rays(selected,game.cells[selected]) else "Choose a highlighted square"
			return
		game.play(selected,i)
		selected = -1
		last = [-1,-1]
		if not game.winner:
			reply(game)
		else:
			show_result()
	else:
		selected = -1
	queue_redraw()

func reply(current):
	await get_tree().create_timer(0.65).timeout
	while panel:
		await get_tree().process_frame
	if game!=current or game.winner:
		return
	var move = game.choose()
	game.play(move.x,move.y)
	last = [move.x,move.y]
	if game.winner:
		show_result()
	queue_redraw()

func show_result():
	notice = "Flag captured" if game.history and abs(game.history[0][1])==12 else "No legal moves"
