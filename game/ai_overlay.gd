extends Node3D

var lines := ImmediateMesh.new()
var ink := StandardMaterial3D.new()
var labels := {}

func _ready():
	hide()
	var drawing := MeshInstance3D.new()
	drawing.mesh = lines
	add_child(drawing)
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.vertex_color_use_as_albedo = true
	ink.no_depth_test = true
	if not InputMap.has_action("debug_ai"):
		InputMap.add_action("debug_ai")
		var key := InputEventKey.new()
		key.keycode = KEY_F3
		InputMap.action_add_event("debug_ai", key)

func _input(event):
	if event.is_action_pressed("debug_ai"):
		visible = not visible

func segment(a, b, color):
	for point in [a,b]:
		lines.surface_set_color(color)
		lines.surface_add_vertex(to_local(point + Vector3.UP * 0.2))

func arc(p, radius, color, direction = Vector3.ZERO):
	var cone = direction != Vector3.ZERO
	var v = direction.normalized() if cone else Vector3.RIGHT
	var last = p
	for i in range(49):
		var angle = deg_to_rad(-30 + 60.0*i/48) if cone else TAU*i/48
		var point = p + v.rotated(Vector3.UP,angle)*radius
		if i or cone: segment(last,point,color)
		last = point
	if cone: segment(last,p,color)

func _process(_dt):
	if not visible: return
	var enemies = get_parent().floor_enemies()
	lines.clear_surfaces()
	for old in labels.keys():
		if not is_instance_valid(old) or old not in enemies:
			labels[old].queue_free()
			labels.erase(old)
	if enemies.is_empty(): return
	lines.surface_begin(Mesh.PRIMITIVE_LINES,ink)
	for e in enemies:
		var c = [Color.CYAN,Color.ORANGE_RED,Color.GREEN_YELLOW][e.state]
		var p = e.global_position
		arc(p,e.perception_radius,c)
		arc(p,16,c,e.facing_dir())
		arc(e.leash_centre(),e.leash_ring(),Color.SLATE_GRAY)
		if is_instance_valid(e._nav_agent):
			var path = e._nav_agent.get_current_navigation_path()
			var prev = p
			for i in range(e._nav_agent.get_current_navigation_path_index(),path.size()):
				segment(prev,path[i],Color.YELLOW)
				prev = path[i]
		if not labels.has(e):
			var l := Label3D.new()
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.no_depth_test = true
			l.pixel_size = 0.008
			add_child(l)
			labels[e] = l
		var label = labels[e]
		label.global_position = p + Vector3.UP*2.5
		label.modulate = c
		var count = clampi(roundi(e.aggro/10.0),0,10)
		label.text = "%s %d [%s%s]" % [Enemy.State.keys()[e.state],e.aggro,"|".repeat(count),".".repeat(10-count)]
	for post in get_tree().get_nodes_in_group("guard_posts"):
		if post.game == get_parent():
			arc(post.global_position,post.trigger_radius,Color.GOLD)
			arc(post.global_position,post.release_radius,Color.VIOLET)
	lines.surface_end()
