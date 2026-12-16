extends Node
## 게임 데이터(JSON) 접근 창구. 시작 시 한 번 로드하고 검증한다.
## 로직은 GameData(core)에 있으며 이 노드는 런타임 보관만 담당한다.

var data: GameData


func _ready() -> void:
	data = GameData.load_from_dir()
	var errors := data.validate()
	for e in errors:
		push_error("DataRegistry: %s" % e)
	if errors.is_empty():
		print("DataRegistry: loaded %d buildings, %d lots, %d districts" % [data.buildings.size(), data.lots.size(), data.districts.size()])
