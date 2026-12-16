class_name DevCommandLine
extends Node
## 개발·자동 검증용 명령줄 옵션 (godot ... -- --옵션). 디버그 빌드에서만 동작.
##   --tod=day|evening|night      시간대
##   --quality=low|medium|high    그래픽 품질
##   --cam=yaw,pitch,distance[,x,z]
##   --preview=LOT:type:level[,LOT:type:level...]
##   --select=LOT
##   --screenshot=/abs/path.png   지정 프레임 후 화면 저장하고 종료
##   --frames=N                   스크린샷까지 대기 프레임 (기본 20)
##   --quit-after-frames=N        스크린샷 없이 N 프레임 후 종료 (스모크 테스트)

var _args: Dictionary = {}


func _ready() -> void:
	if not OS.is_debug_build():
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var parts := a.substr(2).split("=", true, 1)
			_args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	if _args.is_empty():
		return
	_run.call_deferred()


func _run() -> void:
	await get_tree().process_frame
	var city: City = get_tree().get_first_node_in_group("city")
	if _args.has("quality"):
		ViewSettings.set_quality(_args.quality)
	if _args.has("tod") and city:
		ViewSettings.time_of_day = _args.tod
		city.environment_node.set_time_of_day(_args.tod, false)
		ViewSettings.time_of_day_changed.emit(_args.tod)
	if _args.has("preview") and city:
		for spec in str(_args.preview).split(","):
			var p := spec.split(":")
			if p.size() == 3:
				var err := city.preview_building(p[0], p[1], int(p[2]))
				if err != "":
					push_warning(err)
	if _args.has("select") and city:
		city.selection.select(_args.select)
	if _args.has("cam") and city:
		var c := str(_args.cam).split(",")
		city.rig.yaw = float(c[0])
		city.rig.pitch = float(c[1])
		city.rig.distance = float(c[2])
		if c.size() >= 5:
			city.rig.target = Vector3(float(c[3]), 0, float(c[4]))
		city.rig.snap()
	if _args.has("screenshot"):
		for i in int(_args.get("frames", "20")):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := str(_args.screenshot)
		var err := img.save_png(path)
		print("DevCommandLine: screenshot %s (%s)" % [path, error_string(err)])
		get_tree().quit()
	elif _args.has("quit-after-frames"):
		for i in int(_args["quit-after-frames"]):
			await get_tree().process_frame
		print("DevCommandLine: smoke run finished")
		get_tree().quit()
