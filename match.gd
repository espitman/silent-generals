extends RefCounted

const WATER = [42,43,46,47,52,53,56,57]
# Indices 1–10 are ranks, 11 is a bomb and 12 the flag.
const COUNTS = [0,1,8,5,4,4,4,3,2,1,1,6,1]
var cells = []
var revealed = {}
var turn = 1
var winner = 0
var history = []
var moves = 0
var shuttle = {}
var pursuit = {}
var recent = {}

func _init():
	cells.resize(100)
	cells.fill(0)
	for side in [1,-1]:
		var pieces = []
		for rank in COUNTS.size():
			for n in COUNTS[rank]:
				pieces.append(rank*side)
		pieces.shuffle()
		for i in 40:
			cells[i if side < 0 else 99-i] = pieces[i]
	# Avoid a random starting blockade on the six accessible files.
	for side in [1,-1]:
		if not options(side).size():
			var first = 0 if side<0 else 99
			var front = 30 if side<0 else 69
			while abs(cells[first])>10:
				first -= side
			var tmp = cells[first]
			cells[first] = cells[front]
			cells[front] = tmp

func rays(i,unit,vacated=-1):
	var result = []
	if not unit or abs(unit)>10:
		return result
	for d in [-10,10,-1,1]:
		for step in range(1,10 if abs(unit)==2 else 2):
			var j = i+d*step
			if j<0 or j>=100 or j in WATER or (abs(d)==1 and j/10!=i/10):
				break
			var other = 0 if j==vacated else cells[j]
			if other*unit<=0:
				result.append(j)
			if other:
				break
	return result

func threats(i,j):
	var result = []
	for t in rays(j,cells[i],i):
		if cells[t]*cells[i]<0:
			result.append(t)
	return result

func restriction(i,j):
	var side = signi(cells[i])
	var prev = shuttle.get(side,[])
	if prev and prev[0]==j and prev[1]==i and prev[2]>=3:
		return "Three moves between these squares"
	if not cells[j] and pursuit.has(side):
		var chain = pursuit[side]
		if chain.fields.size()>=2 and j not in chain.fields and chain.fled in threats(i,j):
			return "Break the continuous chase"
	return ""

func targets(i):
	var result = []
	if i<0 or i>=100 or winner:
		return result
	for j in rays(i,cells[i]):
		if restriction(i,j)=="":
			result.append(j)
	return result

func options(side=turn):
	var choices = []
	for i in 100:
		if cells[i]*side>0:
			for j in targets(i):
				choices.append(Vector2i(i,j))
	return choices

func track(i,j):
	var prev = shuttle.get(turn,[])
	var reverse = prev and prev[0]==j and prev[1]==i
	shuttle[turn] = [i,j,prev[2]+1 if reverse else 1]
	# Only consecutive threats followed by an escape count. Combat ends a chase.
	if cells[j]:
		pursuit.clear()
		return
	var chased = pursuit.get(-turn,{})
	if chased and i in chased.targets:
		chased.fled = j
	else:
		pursuit.erase(-turn)
	var threatened = threats(i,j)
	var old = pursuit.get(turn,{})
	var fields = old.fields if old and old.fled in threatened else []
	if j not in fields:
		fields.append(j)
	pursuit[turn] = {"targets":threatened,"fields":fields,"fled":-1}

static func battle(a,b):
	if b==12 or (a==3 and b==11) or (a==1 and b==10):
		return 1
	return signi(a-b)

func play(i,j):
	if winner or i<0 or i>=100 or cells[i]*turn<=0 or j not in targets(i):
		return false
	var a = cells[i]
	var b = cells[j]
	track(i,j)
	var known = revealed.has(i) or abs(i-j) not in [1,10]
	revealed.erase(i)
	cells[i] = 0
	if b:
		var delta = battle(abs(a),abs(b))
		if abs(b)==12:
			winner = turn
		cells[j] = a if delta>0 else (b if delta<0 else 0)
		history.push_front([a,b,cells[j]])
		known = true
		recent.clear()
	else:
		cells[j] = a
		recent[j] = moves
	if known and cells[j]:
		revealed[j] = true
	else:
		revealed.erase(j)
	moves += 1
	turn *= -1
	if not winner and options().is_empty():
		winner = -turn
	return true

func choose():
	var best = -INF
	var choice = Vector2i(-1,-1)
	for m in options():
		var i = m.x
		var j = m.y
		var score = randf()*4 + signi(i/10-j/10)*turn
		if moves-recent.get(j,-100)<10:
			score -= 3
		if cells[j]:
			score += 4
			if revealed.has(j):
				score += 9*battle(abs(cells[i]),abs(cells[j]))
		if score>best:
			best = score
			choice = m
	return choice
