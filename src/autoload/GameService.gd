extends Node
## 게임 상태 보관 + 커맨드 실행 창구. UI/3D 는 상태를 읽기만 하고, 변경은 execute() 로만 한다.

const TICK_INTERVAL := 0.5
## 정산 자체는 타임스탬프로 재계산되므로 저장이 늦어도 수익은 사라지지 않는다.
## 주기 저장은 "마지막 접속 시각"(부재 시간 표시·시계 역행 감지)을 최신으로 유지하기 위함.
const AUTOSAVE_INTERVAL := 30.0

var state: PlayerState
var backend: GameBackend = LocalBackend.new()
## 불러오기 직후 tick 에서 발생한 이벤트 (부재 중 준공 등) — HUD 가 표시
var offline_events: Array[Dictionary] = []
## 불러오기 직후 부재 중 결과 요약 (OfflinePopup 이 표시). 보여줄 것이 없으면 빈 Dictionary.
##   { away_sec, rent_gained, collectable, completed, upgraded, capped }
var offline_report: Dictionary = {}

var _tick_timer := 0.0
var _autosave_timer := AUTOSAVE_INTERVAL


func _ready() -> void:
	var loaded := SaveService.load_state()
	if loaded != null:
		_resume(loaded, false)
	else:
		state = PlayerState.new_game(DataRegistry.data, GameClock.now())
		offline_events = _tick(false)
	_save()


## 저장본으로 재개: 시계 복원 → 부재 중 경과 반영 → 요약 작성
func _resume(loaded: PlayerState, emit: bool) -> void:
	state = loaded
	GameClock.restore(state.last_trusted_time)
	var away := GameClock.now() - state.last_trusted_time
	var before := Settlement.total_buffer(state)
	offline_events = _tick(emit)
	offline_report = OfflineReport.build(state, data(), offline_events, away, Settlement.total_buffer(state) - before)


func data() -> GameData:
	return DataRegistry.data


func execute(cmd: Dictionary) -> CommandResult:
	var now := GameClock.now()
	_tick(true)
	var r := backend.execute(state, data(), cmd, now)
	if r.ok:
		for e in r.events:
			EventBus.game_event.emit(e)
		_save()
		EventBus.state_changed.emit()
	return r


## 검증만 (버튼 활성/비활성 사유 표시용)
func check(cmd: Dictionary) -> CommandResult:
	return CommandProcessor.check(state, data(), cmd, GameClock.now())


func total_assets() -> int:
	return Progression.total_assets(state, data())


func net_per_hour() -> int:
	return Settlement.total_net_per_hour(state, data())


func uncollected() -> int:
	return Settlement.total_buffer(state)


func new_game() -> void:
	SaveService.delete_save()
	GameClock.reset_for_new_game()
	state = PlayerState.new_game(data(), GameClock.now())
	offline_events.clear()
	offline_report = {}
	_save()
	EventBus.offline_report.emit({})
	EventBus.state_changed.emit()


## 디스크에서 다시 불러오기 (재시작 시뮬레이션·테스트용)
func reload_from_disk() -> bool:
	var loaded := SaveService.load_state()
	if loaded == null:
		return false
	_resume(loaded, true)
	EventBus.state_changed.emit()
	if not offline_report.is_empty():
		EventBus.offline_report.emit(offline_report)
	return true


## 개발용
func dev_set_cash(amount: int) -> void:
	if not OS.is_debug_build():
		return
	state.cash = amount
	_tick(true)
	_save()
	EventBus.state_changed.emit()


## 개발용: 지금 저장하고 seconds 뒤에 다시 접속한 것처럼 불러온다 (부재 중 팝업 확인용)
func dev_simulate_away(seconds: int) -> void:
	if not OS.is_debug_build():
		return
	_save()
	GameClock.dev_advance(seconds)
	reload_from_disk()


func dev_advance(seconds: int) -> void:
	GameClock.dev_advance(seconds)
	_tick(true)


func _process(delta: float) -> void:
	_tick_timer -= delta
	if _tick_timer <= 0.0:
		_tick_timer = TICK_INTERVAL
		_tick(true)
	_autosave_timer -= delta
	if _autosave_timer <= 0.0:
		_autosave_timer = AUTOSAVE_INTERVAL
		_save()


## 시간 경과 처리. emit=true 면 이벤트·상태 변경 시그널 발생 및 저장.
func _tick(emit: bool) -> Array[Dictionary]:
	var events := backend.tick(state, data(), GameClock.now())
	if GameClock.clock.rollback_detected:
		GameClock.clock.rollback_detected = false
		EventBus.toast.emit("기기 시간이 뒤로 변경되어 마지막 정상 시각을 기준으로 진행합니다", "error")
	if emit and not events.is_empty():
		for e in events:
			EventBus.game_event.emit(e)
		_save()
		EventBus.state_changed.emit()
	return events


func _save() -> void:
	var now := GameClock.now()
	state.last_trusted_time = now
	SaveService.save_state(state, now)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if state != null:
			_save()
