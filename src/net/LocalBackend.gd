class_name LocalBackend
extends GameBackend
## 로컬 실행 백엔드. 주의: 로컬 실행은 조작 가능하므로 결제·순위 도입 전 서버 백엔드로 전환한다.


func execute(state: PlayerState, data: GameData, cmd: Dictionary, now: int) -> CommandResult:
	return CommandProcessor.execute(state, data, cmd, now)


func tick(state: PlayerState, data: GameData, now: int) -> Array[Dictionary]:
	return CommandProcessor.tick(state, data, now)
