extends SceneTree
func _initialize():
	var scene = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await create_timer(1.5).timeout
	print("start ",root.mode," ",root.size)
	for p in [scene.MINIMIZE,scene.CLOSE]:
		var e = InputEventMouseButton.new()
		e.position = p
		e.button_index = 1
		e.pressed = true
		scene._input(e)
		if p==scene.CLOSE:
			return
		await create_timer(2).timeout
		print("after ",root.mode)
		root.mode = Window.MODE_WINDOWED
		root.grab_focus()
		await create_timer(2).timeout
		print("restored ",root.mode)
	print("close failed")
	quit()
