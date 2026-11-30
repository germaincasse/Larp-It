extends Node
var stage: Node

func _find(n: Node) -> Node:
	if n.get_script() != null and (n.get_script() as Script).resource_path.ends_with("stage_phase.gd"):
		return n
	for c in n.get_children():
		var f := _find(c)
		if f != null:
			return f
	return null

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("C:/Users/Lou/AppData/Local/Temp/claude/681f2669654267f7/cec3dc71-6a2b-4a15-8022-1ead193ddb43/scratchpad/ragdoll_fixed2/" + name + ".png")

func _ready() -> void:
	for i in 5: await get_tree().process_frame
	await MockGame.start(Game.Phase.TALK, MockGame.Speaker.OTHER, 2, Game.TestRole.NORMAL)
	await get_tree().create_timer(4.0).timeout
	stage = _find(get_tree().root)
	var bot: Avatar = null
	for id in Net.player_ids():
		if id == Net.local_id():
			bot = stage._avatar_of(id)
	var cam := Camera3D.new()
	get_tree().root.add_child(cam)
	var at := bot.global_position + Vector3(0, 0.6, 0)
	var inward := (Vector3(0, 1, 2.4) - bot.global_position) * Vector3(1, 0, 1)
	cam.look_at_from_position(at + inward.normalized() * 3.0 + Vector3(0, 1.5, 0), at)
	cam.make_current()
	await _shot("0_before")
	var def: ThrowableDef = Game.throwables.find(&"banana")
	var target := bot.get_eye_position()
	var origin := target + Vector3(0, 0.5, 4)
	stage._fx.spawn_projectile(0, def, origin, ItemEffects.lob(origin, target, def))
	var i := 1
	for t in [0.3, 0.5, 0.4, 0.4, 0.6]:
		await get_tree().create_timer(t).timeout
		await _shot("%d" % i)
		i += 1
		print("PROBE cam=", get_viewport().get_camera_3d().global_position, " ragdoll=", bot.is_ragdoll(), " pos=", bot.global_position, " pose=", bot.get_pose())
	Net.leave()
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()
