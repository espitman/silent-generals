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
const UNIT_NAMES = [
	"", "Spy", "Scout", "Miner", "Sergeant", "Lieutenant", "Captain",
	"Major", "Colonel", "General", "Field Marshal", "Bomb", "Flag"
]
var selected = -1
var setup = true
var last = [-1,-1]
const THINK = 0.55
const FOCUS = 0.65
var move_time = 0.0
var travel = 0.0
const BATTLE_DURATION = 1.0
var battle_left = 0.0
var moving = false
var move_caption = ""
const TYPEFACE = preload("res://fonts/LibreBaskerville.ttf")
var fonts = {}
var clean_ui: Texture2D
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
	for spacing in range(9):
		var face = FontVariation.new()
		face.base_font = TYPEFACE
		face.spacing_glyph = spacing
		face.variation_opentype = {"wght":500}
		fonts[spacing] = face
	prepare_ui()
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
	if battle_left>0:
		battle_left = maxf(0,battle_left-dt)
		queue_redraw()
		return
	if victory_visible():
		victory_time += dt
		queue_redraw()
		return
	if not setup and not game.winner and not panel:
		var k = 1 if game.turn==1 and not moving else 0
		clocks[k] += dt
	if moving and not panel and not game.winner:
		advance_reply(minf(dt,0.1))
		queue_redraw()
	elif int(pulse*5)!=int((pulse-dt)*5):
		queue_redraw()

func label(s,x,y,w,size=22,color=GOLD,tracking=-1):
	var text = str(s).to_upper()
	var numeric = text.replace(":","").is_valid_int()
	var spacing = tracking if tracking>=0 else (0 if numeric else clampi(roundi(size*0.1),1,8))
	var face = fonts[spacing]
	var px = roundi(size*0.9)
	while px>8 and face.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>w:
		px -= 1
	var baseline = Vector2(x,y-roundi((size*0.7-px*0.76)*0.5))
	draw_string(face,baseline,text,HORIZONTAL_ALIGNMENT_CENTER,w,px,color)

# Remove baked-in captions while retaining the surrounding artwork.
func prepare_ui():
	var img = UI.get_image()
	for r in [Rect2i(142,290,146,34),Rect2i(215,415,145,32),Rect2i(242,611,88,33),
			Rect2i(1451,747,143,33),Rect2i(1468,818,124,32),Rect2i(1384,73,211,42),Rect2i(1396,412,187,41)]:
		for x in range(r.position.x,r.end.x):
			var top = img.get_pixel(x,r.position.y)
			var bottom = img.get_pixel(x,r.end.y)
			for y in range(r.position.y,r.end.y):
				img.set_pixel(x,y,top.lerp(bottom,float(y-r.position.y)/r.size.y))
	clean_ui = ImageTexture.create_from_image(img)

func fixed_labels():
	label("Classic",139,314,152,19,GOLD,5)
	label("Opponent",210,439,155,19)
	label("You",215,636,141,25,GOLD,4)
	label("Settings",1447,771,152,20)
	label("Resign",1447,842,152,20)
	label("Battle Log",1383,103,212,25,Color("ffe5b6"),4)
	label("Captured",1394,351,192,25,Color("ffe5b6"),4)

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

# Clip atlas corners to the token rim, including during lift and landing.
func token_face(texture,source,rect,radius):
	var points = PackedVector2Array()
	var uv = PackedVector2Array()
	var inset = Vector2.ONE*(0.5-radius)
	for corner in 4:
		var axis = [Vector2(1,1),Vector2(-1,1),Vector2(-1,-1),Vector2(1,-1)][corner]
		for step in 9:
			var angle = (corner+step/8.0)*PI/2
			var f = Vector2(0.5,0.5)+axis*inset+Vector2.from_angle(angle)*radius
			points.append(rect.position+f*rect.size)
			uv.append((source.position+f*source.size)/texture.get_size())
	draw_colored_polygon(points,Color.WHITE,uv,texture)

func tile(center,v,size,hidden=false,exposed=false):
	var rect = Rect2(center-Vector2.ONE*size/2,Vector2.ONE*size)
	box(rect.grow(1),Color("66000000"),size*0.21)
	if hidden:
		token_face(UI,Rect2(515,59,68,67),rect,0.24)
		return
	var k = 10-abs(v) if abs(v)<=10 else abs(v)-1
	token_face(RED if v>0 else BLUE,Rect2(k%4*362+2,k/4*362+2,358,358),rect,0.135)
	if exposed:
		revealed_border(center,size)
	if ranks and abs(v)<=10:
		var p = rect.end-Vector2.ONE*size*0.18
		draw_circle(p,size*0.19,GOLD,true,-1,true)
		draw_circle(p,size*0.17,Color("14100a"),true,-1,true)
		label(abs(v),p.x-size*0.3,p.y+size*0.09,size*0.6,int(size*0.26))

func revealed_border(center, size):
	var half = size*0.5-4.6
	var radius = 6.5
	var ink = Color("efc985")
	for side in 4:
		draw_set_transform(center,side*PI/2)
		var corner = Vector2(half-radius,radius-half)
		draw_arc(corner,radius,-1.52,-0.05,12,ink,1.3,true)
		var pitch = (half-radius)*2/7
		for n in 7:
			var start = Vector2(radius-half+(n+0.22)*pitch,-half)
			var end = start+Vector2(0.56*pitch,0)
			draw_line(start,end,Color("3b1a0bd0"),2.1,true)
			draw_line(start,end,ink,1.15,true)
	draw_set_transform(Vector2.ZERO)

func board():
	var legal = game.targets(selected) if selected>=0 and not setup else []
	for i in 100:
		var r = cell(i)
		if i in Rules.WATER:
			region(r)
			continue
		var stone = cell(STONES[(i*7+i/10)%STONES.size()])
		draw_texture_rect_region(UI,r,stone)

		var p = r.get_center()
		var v = game.cells[i]
		if v and not (moving and i==last[0] and move_time>=THINK):
			var hidden = v<0 and not game.revealed.has(i)
			tile(p,v,68 if hidden else min(r.size.y-3,80),hidden,v>0 and game.revealed.has(i))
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

	if last[0]>=0 and travel>0 and move_time>=THINK:
		draw_reply()

func draw_reply():
	var src = cell(last[0])
	var dst = cell(last[1])
	var a = src.get_center()
	var b = dst.get_center()
	var t = clampf((move_time-THINK-FOCUS)/travel,0,1)
	var focus = smoothstep(THINK,THINK+FOCUS,move_time)
	var settle = smoothstep(THINK+FOCUS+travel,THINK+FOCUS+travel+0.55,move_time)
	var lift = focus*(1.0-smoothstep(0.74,1.0,t))
	var progress = smoothstep(0,1,t)
	var pos = a.lerp(b,progress)
	var gold = Color("ffcd69")
	var strength = focus*(1.0-settle)
	# A recessed footprint at departure and a warm pool of light at arrival.
	for n in range(12):
		var radius = 39-n*1.6
		draw_circle(a,radius,Color(0.22,0.10,0.02,0.032*focus),true,-1,true)
		draw_circle(b,58-n*3,Color(1,0.64,0.12,0.022*progress),true,-1,true)
	if progress>0:
		var axis = a.direction_to(b)
		var normal = axis.orthogonal()
		var length = a.distance_to(pos)
		for n in range(1,ceil(length/12.0)):
			if a.distance_to(b)-n*12.0 < 38:
				break
			var f = n*12.0/length
			var dot = a.lerp(pos,f)
			draw_circle(dot,3.8,Color(0.29,0.13,0.02,0.20))
			draw_circle(dot,2.4,Color(gold,0.56+0.4*f))
			if moving:
				var drift = normal*10*sin(n*3.8+pulse*3)
				draw_circle(dot+drift,1.6,Color(1,0.94,0.68,strength*f),true,-1,true)
	if not moving or t>=1:
		for n in range(1,7):
			box(dst.grow(-n),Color(1,0.65,0.14,0.018+strength*0.024),13)
		return
	var hidden = not game.revealed.has(last[0])
	var size = (68 if hidden else min(src.size.y-3,80))+9*lift
	pos.y -= 9*lift
	for n in range(10):
		var width = size+7-n*1.6
		box(Rect2(pos-Vector2.ONE*width/2+Vector2(1,8)*lift,Vector2.ONE*width),Color(0.09,0.04,0.01,0.068*lift),18)
		box(Rect2(pos-Vector2.ONE*width/2,Vector2.ONE*width),Color(1,0.69,0.21,0.038*lift),18)
	tile(pos,game.cells[last[0]],size,hidden)

func brass_panel(rect, fill):
	box(rect.grow(4),Color("55020706"),19)
	box(rect,Color("946328"),16)
	box(Rect2(rect.position,Vector2(rect.size.x,rect.size.y-3)),Color("e1be81"),16)
	box(rect.grow(-1.6),fill,15)

var title_emblem: Texture2D

func winged_star(center, factor=0.53):
	if not title_emblem:
		# Sample the original title emblem; key out the green felt once per scene.
		var logo = UI.get_image().get_region(Rect2i(117,68,204,62))
		logo.convert(Image.FORMAT_RGBA8)
		for y in logo.get_height():
			for x in logo.get_width():
				var pixel = logo.get_pixel(x,y)
				var warmth = pixel.r - pixel.g
				pixel.a = smoothstep(0.06,0.15,warmth) * smoothstep(0.24,0.41,pixel.r)
				pixel.a = maxf(pixel.a,smoothstep(0.58,0.82,pixel.r))
				logo.set_pixel(x,y,pixel)
		logo.fix_alpha_edges()
		title_emblem = ImageTexture.create_from_image(logo)
	var size = title_emblem.get_size()*factor
	draw_texture_rect(title_emblem,Rect2(center-size/2,size),false)

func unit_card():
	var unit = game.cells[selected] if selected>=0 and not game.winner else 0
	var r = Rect2(1337,560,304,145)
	brass_panel(r,Color("211914"))
	box(r.grow(-6),Color("855a32"),11)
	box(r.grow(-7),Color("321b16") if unit else Color("10231f"),10)
	var portrait = Rect2(1351,579,107,107)
	if unit:
		var k = 10-unit if unit<=10 else unit-1
		draw_texture_rect_region(RED,portrait,Rect2(k%4*362,k/4*362,362,362))
	else:
		winged_star(portrait.get_center())
	label("Red Army",1460,602,167,15,Color("dbac69"))
	var title = UNIT_NAMES[unit] if unit else "Select a piece"
	label(title,1460,641,167,28 if title.length()<10 else 22,Color("fff0ce"))
	for x in [1489,1554]:
		draw_line(Vector2(x,654),Vector2(x+44,654),Color("a5743e"),1.2)
	draw_set_transform(Vector2(1543,654),PI/4)
	draw_rect(Rect2(-3,-3,6,6),GOLD)
	draw_set_transform(Vector2.ZERO)
	var detail = "Rank  %d" % unit if unit<=10 else "Stationary"
	if unit:
		label(detail,1460,679,167,18,Color("e2be87"))

func records():
	# Preserve the original lettering while reflowing the sidebar.
	draw_texture_rect_region(UI,Rect2(1317,112,348,603),Rect2(1317,662,348,58))
	draw_texture_rect_region(clean_ui,Rect2(1338,317,304,48),Rect2(1338,407,304,48))
	brass_panel(Rect2(1337,122,304,184),Color("0c1a17"))
	brass_panel(Rect2(1337,375,304,144),Color("0b1916"))
	label("Selected Unit",1337,548,304,21,Color("ffe5b6"),3)
	unit_card()
	for n in [1,2]:
		draw_line(Vector2(1347,124+n*60),Vector2(1631,124+n*60),Color("534c36"))
	var lost = [{},{}]
	for n in game.history.size():
		var h = game.history[n]
		if n<3:
			var y = 154+n*60
			tile(Vector2(1411,y),h[0],52)
			tile(Vector2(1564,y),h[1],52)
			draw_texture_rect_region(UI,Rect2(1466,y-22,46,44),Rect2(1459,141,60,58))
		for v in [h[0],h[1]]:
			if h[2]!=v:
				var counts = lost[0 if v>0 else 1]
				counts[v] = counts.get(v,0)+1
	if not game.history:
		label("No battles yet",1349,221,280,22)
	for side in 2:
		var row = lost[side]
		var y = 413+side*68
		if row.is_empty():
			label("—",1341,y+6,296)
		var keys = row.keys()
		keys.sort()
		var columns = min(6,keys.size())
		var size = 32 if keys.size()>6 else min(60,280/max(1,columns))
		for n in keys.size():
			var v = keys[n]
			var p = Vector2(1489+(n%columns-(columns-1)*0.5)*(280.0/columns),y)
			if keys.size()>6:
				p.y += 32*(n/columns)-16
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
			draw_texture_rect_region(clean_ui,dst,src)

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

var title_backdrop: Texture2D

func draw_title():
	# Blend the felt above and below the lettering baked into the original board.
	if not title_backdrop:
		var src = UI.get_image().get_region(Rect2i(44,134,342,153))
		var bg = src.duplicate()
		for y in 153:
			var t = smoothstep(0,152,y)
			for x in 342:
				var weight = smoothstep(0,12,x)*(1.0-smoothstep(329,341,x))
				weight *= smoothstep(0,10,y)*(1.0-smoothstep(137,152,y))
				var felt = src.get_pixel(x,roundi(pingpong(y,7.0))).lerp(src.get_pixel(x,141+roundi(pingpong(y,9.0))),t)
				bg.set_pixel(x,y,src.get_pixel(x,y).lerp(felt,weight))
		title_backdrop = ImageTexture.create_from_image(bg)
	draw_texture(title_backdrop,Vector2(44,134))
	var y = 201
	for word in str(ProjectSettings.get_setting("application/config/name")).to_upper().split(" "):
		label(word,48,y+3,334,62,Color("080f0e"),4)
		label(word,48,y,334,62,Color("ffeac4"),4)
		y += 64

func _draw():
	draw_surround()
	draw_title()
	board()
	records()
	fixed_labels()
	for k in 2:
		var y = 466+208*k
		box(Rect2(221,y,141,44),Color("151711"))
		var t = floori(clocks[k])
		label("%02d:%02d" % [t/60,t%60],220,y+34,143,37,Color("ffe9c2"))
	draw_button_grain()
	var msg = "START BATTLE" if setup else "YOUR TURN"
	if game.turn<0 or moving:
		msg = "OPPONENT"
	if game.winner:
		msg = "VICTORY  ·  NEW" if game.winner==1 else "DEFEAT  ·  NEW"
	label(msg,113,835,198,23,Color("421e0a"))
	label(msg,113,833,198,23)
	if notice:
		label(notice,8,912,400,19)
	elif move_caption:
		label(move_caption,8,912,400,18)
	elif setup:
		label("Select two pieces to swap",56,881,312,14,Color("d4c29f"),1)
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

	if battle_left>0:
		draw_battle()
	elif victory_visible():
		draw_victory()
	if OS.has_feature("pc"):
		window_button(CLOSE)
		window_button(MINIMIZE)

func resolve_move(from_cell,to_cell):
	var count = game.history.size()
	if game.play(from_cell,to_cell) and game.history.size()>count:
		battle_left = BATTLE_DURATION

func draw_battle():
	var fight = game.history[0]
	var result = fight[2]
	var title = "Both pieces lost" if not result else ("You won the battle" if result>0 else "Opponent won the battle")
	if abs(fight[1])==12:
		title = "You captured the flag" if result>0 else "Opponent captured the flag"
	draw_rect(Rect2(-position,get_viewport_rect().size),Color(0.01,0.04,0.04,0.66))
	brass_panel(Rect2(528,278,614,385),Color("0c2220"))
	label("Battle Result",528,325,614,20)
	for side in 2:
		var x = 686+298*side
		var unit = fight[side] if fight[0]>0 else fight[1-side]
		var role = "Attacker" if unit==fight[0] else "Defender"
		label(("You" if unit>0 else "Opponent")+"  ·  "+role,x-135,362,270,19,Color("f4e3bf"))
		if unit==result:
			box(Rect2(x-81,377,162,162),GOLD,24)
		tile(Vector2(x,458),unit,154)
		label(UNIT_NAMES[abs(unit)],x-130,574,260,26,Color("fff2d6"))
	draw_texture_rect_region(UI,Rect2(799,423,72,70),Rect2(1459,141,60,58))
	label(title,528,627,614,32)
	draw_rect(Rect2(565,645,540*battle_left/BATTLE_DURATION,2),GOLD)

const AGAIN = Rect2(852,622,246,61)
const REVIEW = Rect2(572,622,246,61)
var victory_time = 0.0
var reviewing = false

func victory_visible():
	return game.winner==1 and not reviewing and battle_left<=0

func draw_victory():
	var intro = smoothstep(0,0.48,victory_time)
	draw_rect(Rect2(-position,get_viewport_rect().size),Color(0.005,0.022,0.024,0.73*intro))
	var center = Vector2(835,470)
	var zoom = 0.88+intro*0.12
	draw_set_transform(center*(1-zoom),0,Vector2.ONE*zoom)
	var plaque = Rect2(472,219,726,513)
	for i in 12:
		box(plaque.grow(i*2),Color(0,0,0,0.055),26)
	brass_panel(plaque,Color("281910"))
	box(plaque.grow(-6),Color("bc904d"),13)
	box(plaque.grow(-8),Color("0a2423"),12)
	box(plaque.grow(-15),Color("76562f"),9)
	box(plaque.grow(-16),Color("102c29"),9)
	for side in [-1,1]:
		for vertical in [-1,1]:
			var corner = center+Vector2(346*side,234*vertical)
			for offset in [0,7]:
				var c = corner-Vector2(side,vertical)*offset
				draw_polyline(PackedVector2Array([c-Vector2(60*side,0),c-Vector2(20*side,0),c-Vector2(0,20*vertical),c-Vector2(0,60*vertical)]),GOLD,1.3,true)
	# Fan of light behind the original insignia.
	var crest = Vector2(835,250)
	for i in 44:
		var theta = i*TAU/44+victory_time*0.045
		var length = 165+48*sin(i*12.3)
		var end = crest+Vector2.from_angle(theta)*length
		var width = Vector2.from_angle(theta+PI/2)*10
		draw_polygon(PackedVector2Array([crest,end-width,end+width]),PackedColorArray([Color(1,0.76,0.27,0.24),Color.TRANSPARENT,Color.TRANSPARENT]))
	for i in 28:
		draw_circle(crest,140-i*4,Color(1,0.67,0.14,0.018))
	for i in 90:
		var t = fposmod(victory_time*0.22+i*0.618,1.0)
		var p = Vector2(835+sin(i*71.8)*420,420-320*t)
		draw_circle(p,1.1+0.9*cos(i),Color(1,0.83,0.42,sin(t*PI)*0.85),true,-1,true)
	draw_circle(crest,75,Color("ba8640"),true,-1,true)
	draw_circle(crest,71,Color("072021"),true,-1,true)
	draw_arc(crest,65,0,TAU,100,GOLD,1.4,true)
	winged_star(crest,1.65)
	label("Victory",475,412,720,70,Color("603716"))
	label("Victory",475,408,720,70,Color("ffe2a1"))
	var flag = game.history and abs(game.history[0][1])==12
	label("You captured the enemy flag" if flag else "Your opponent has no legal moves",475,456,720,26,Color("fff3db"))
	for y in [487,593]:
		draw_line(Vector2(555,y),Vector2(1115,y),Color("937446"),1,true)
	var t = int(clocks[0]+clocks[1])
	var values = [str(game.moves),"%02d:%02d" % [t/60,t%60],str(game.history.size())]
	for i in 3:
		var x = 535+200*i
		label(values[i],x,540,200,34)
		label(["MOVES","DURATION","BATTLES"][i],x,570,200,16,Color("ded1b2"))
	for btn in [REVIEW,AGAIN]:
		var hover = btn.has_point(get_local_mouse_position())
		var fill = Color("e6bb71") if btn==AGAIN else Color("123734")
		brass_panel(btn,fill.lightened(0.14) if hover else fill)
		label("Play again" if btn==AGAIN else "View board",btn.position.x,661,246,24,Color("321f0e") if btn==AGAIN else GOLD)
	draw_set_transform(Vector2.ZERO)

func reset_game():
	reviewing = false
	victory_time = 0.0
	battle_left = 0.0
	moving = false
	move_caption = ""
	move_time = 0.0
	game = Rules.new()
	notice = ""
	setup = true
	selected = -1
	last = [-1,-1]
	clocks = [0.0,0.0]
	panel = ""

func _input(event):
	if battle_left>0 and event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		battle_left = 0.0
		get_viewport().set_input_as_handled()
		queue_redraw()
		return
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
	if battle_left>0:
		return
	var pos = to_local(event.position)
	if victory_visible():
		if victory_time>=0.48:
			if AGAIN.has_point(pos):
				reset_game()
			elif REVIEW.has_point(pos):
				reviewing = true
			queue_redraw()
		return
	notice = ""
	queue_redraw()
	if panel:
		for n in 3:
			if Rect2(636,415+n*68,420,53).has_point(pos):
				if panel=="Resign?":
					if n==0:
						game.winner = -1
						moving = false
						last = [-1,-1]
						move_caption = ""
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
	if moving or game.winner or game.turn<0:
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
		resolve_move(selected,i)
		selected = -1
		last = [-1,-1]
		move_caption = ""
		if not game.winner:
			reply()
		else:
			show_result()
	else:
		selected = -1
	queue_redraw()

func reply():
	var move = game.choose()
	last = [move.x,move.y]
	travel = 0.75 + 0.11*cell(move.x).get_center().distance_to(cell(move.y).get_center())/85
	move_time = 0.0
	moving = true

func advance_reply(dt):
	move_time += dt
	var arrival = THINK+FOCUS+travel
	if move_time < arrival:
		return
	# Keep the original position until the moving piece reaches its target.
	if game.turn<0:
		var target = game.cells[last[1]]
		resolve_move(last[0],last[1])
		move_caption = "Blue moved"
		if target:
			var survivor = game.cells[last[1]]
			move_caption = "Both pieces fell" if not survivor else ("Blue wins" if survivor<0 else "Red wins")
			move_caption += "  ·  "+UNIT_NAMES[abs(game.history[0][0])]+" vs "+UNIT_NAMES[target]
		if game.winner:
			moving = false
			show_result()
	if move_time>=arrival+0.55:
		moving = false

func show_result():
	notice = "Flag captured" if game.history and abs(game.history[0][1])==12 else "No legal moves"
