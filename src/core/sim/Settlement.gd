class_name Settlement
extends RefCounted
## 임대 정산 (ECONOMY_BALANCE.md §3). 정수 연산만 사용해 서버(8단계)와 결과가 같도록 한다.
##
## - 건물마다 미수령 버퍼(rent_buffer)에 순임대가 쌓인다. 상한 = 시간당 순임대 × offline_cap_hours.
## - 버퍼가 가득 차면 그 뒤 시간의 임대는 사라진다 (자주 수령할 이유 + 시간 조작 피해 상한).
## - 1원 미만 끝수는 rent_carry_milli 에 보관한다. 그래서 1초씩 나눠 정산하든 한 번에 정산하든 결과가 같다.
##   rent_carry_milli 단위: (밀리원 × 초 / 시간) — 3,600,000 이 모이면 1원.
## - 업그레이드 중에도 현재 레벨 임대가 계속 쌓인다. 공사(신축) 중에는 쌓이지 않는다.

const UNITS_PER_WON := 3_600_000  # 1000(밀리) × 3600(초)


## 시간당 순임대 (밀리원, 0 이상)
static func rate_milli_per_hour(data: GameData, lot: Dictionary, b: BuildingState) -> int:
	return maxi(0, roundi(RentMath.net_per_hour(data, lot, b.building_type, b.level) * 1000.0))


static func cap_hours(data: GameData) -> int:
	return int(data.economy.get("offline_cap_hours", 8))


## 버퍼 상한 (원)
static func buffer_cap(data: GameData, lot: Dictionary, b: BuildingState) -> int:
	return rate_milli_per_hour(data, lot, b) * cap_hours(data) / 1000


static func earns_rent(b: BuildingState) -> bool:
	return b != null and b.status != BuildingState.STATUS_CONSTRUCTING


## until 시각까지 정산. 버퍼에 더해진 금액(원)을 반환한다.
static func accrue(data: GameData, lot: Dictionary, b: BuildingState, until: int) -> int:
	if not earns_rent(b) or until <= b.rent_settled_at:
		return 0
	var cap := buffer_cap(data, lot, b)
	var elapsed := until - b.rent_settled_at
	b.rent_settled_at = until
	if b.rent_buffer >= cap:
		b.rent_carry_milli = 0
		return 0
	# 상한까지 채우는 데 필요한 시간보다 길면 잘라도 결과는 같다 (int64 넘침 방지)
	elapsed = mini(elapsed, cap_hours(data) * 3600 + 1)
	var units := b.rent_carry_milli + elapsed * rate_milli_per_hour(data, lot, b)
	var gain := units / UNITS_PER_WON
	var carry := units % UNITS_PER_WON
	if b.rent_buffer + gain >= cap:
		gain = cap - b.rent_buffer
		carry = 0
	b.rent_buffer += gain
	b.rent_carry_milli = carry
	return gain


## 상태를 바꾸지 않고 now 시각의 미수령액을 계산 (UI·검증용)
static func preview_buffer(data: GameData, lot: Dictionary, b: BuildingState, now: int) -> int:
	if not earns_rent(b):
		return 0
	var copy := BuildingState.from_dict(b.to_dict())
	accrue(data, lot, copy, mini(now, copy.job_ends_at) if copy.status == BuildingState.STATUS_UPGRADING else now)
	return copy.rent_buffer


## 플레이어 전체 시간당 순임대 (원, 운영·업그레이드 중 건물)
static func total_net_per_hour(state: PlayerState, data: GameData) -> int:
	var milli := 0
	for id in state.lots:
		var b: BuildingState = state.lots[id].building
		if earns_rent(b):
			milli += rate_milli_per_hour(data, data.get_lot(id), b)
	return milli / 1000


static func total_buffer(state: PlayerState) -> int:
	var total := 0
	for l in state.lots.values():
		if l.building != null:
			total += l.building.rent_buffer
	return total
