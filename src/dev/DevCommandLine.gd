class_name DevCommandLine
extends Node
## 개발·자동 검증용 명령줄 옵션 (godot ... -- --옵션). 디버그 빌드에서만 동작.
##   --save-slot=이름              저장 슬롯 (SaveService 가 처리)
##   --newgame                     저장 삭제 후 새 게임
##   --cash=N                      현금 설정
##   --do=buy:LOT,build:LOT:type,upgrade:LOT,collect:LOT,collectall,advance:SEC,away:SEC,...
##                                 실제 게임 커맨드를 순서대로 실행 (away = 저장 후 SEC초 뒤 재접속 → 부재 중 팝업)
##                                 sell:LOT, rebuild:LOT:type, claim (현재 튜토리얼 보상), attend (출석)
##   --open=missions|company       모달 창 열기 (스크린샷용)
##   --tod=day|evening|night       시간대
##   --quality=low|medium|high     그래픽 품질
##   --cam=yaw,pitch,distance[,x,z]
##   --select=LOT
##   --screenshot=/abs/path.png    지정 프레임 후 화면 저장하고 종료
##   --frames=N                    스크린샷까지 대기 프레임 (기본 20)
##   --quit-after-frames=N         스크린샷 없이 N 프레임 후 종료 (스모크 테스트)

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
	if _args.has("newgame"):
		GameService.new_game()
	if _args.has("cash"):
		GameService.dev_set_cash(int(_args.cash))
	if _args.has("do"):
		for step in str(_args["do"]).split(","):
			var p := step.split(":")
			var r: CommandResult = null
			match p[0]:
				"buy":
					r = GameService.execute({"type": "buy_lot", "lot_id": p[1]})
				"build":
					r = GameService.execute({"type": "start_construction", "lot_id": p[1], "building_type": p[2]})
				"upgrade":
					r = GameService.execute({"type": "start_upgrade", "lot_id": p[1]})
				"collect":
					r = GameService.execute({"type": "collect_rent", "lot_id": p[1]})
				"collectall":
					r = GameService.execute({"type": "collect_all"})
				"advance":
					GameService.dev_advance(int(p[1]))
				"away":
					GameService.dev_simulate_away(int(p[1]))
				"sell":
					r = GameService.execute({"type": "sell_lot", "lot_id": p[1]})
				"rebuild":
					r = GameService.execute({"type": "rebuild", "lot_id": p[1], "building_type": p[2]})
				"claim":
					var q := Quests.current_tutorial(GameService.state, GameService.data())
					r = GameService.execute({"type": "claim_quest", "quest_id": str(q.get("id", ""))})
				"attend":
					r = GameService.execute({"type": "claim_attendance"})
			if r != null and not r.ok:
				push_warning("DevCommandLine: %s → %s" % [step, r.message()])
			await get_tree().process_frame
	if _args.has("quality"):
		ViewSettings.set_quality(_args.quality)
	if _args.has("tod") and city:
		ViewSettings.time_of_day = _args.tod
		city.environment_node.set_time_of_day(_args.tod, false)
		ViewSettings.time_of_day_changed.emit(_args.tod)
	if _args.has("select") and city:
		city.selection.select(_args.select)
	if _args.has("open"):
		var hud := get_tree().root.find_child("GameHud", true, false)
		if hud:
			var panel = {"missions": hud.missions, "company": hud.company}.get(str(_args.open))
			if panel:
				panel.open()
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
