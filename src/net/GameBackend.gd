class_name GameBackend
extends RefCounted
## 게임 규칙 실행 백엔드 인터페이스.
## LocalBackend: 기기 안에서 CommandProcessor 실행 (MVP).
## SupabaseBackend (8단계): 같은 커맨드를 서버 RPC 로 보내고 서버가 확정한 상태를 받는다.


func execute(_state: PlayerState, _data: GameData, _cmd: Dictionary, _now: int) -> CommandResult:
	return CommandResult.fail(ErrorCodes.UNKNOWN_COMMAND)


func tick(_state: PlayerState, _data: GameData, _now: int) -> Array[Dictionary]:
	return []
