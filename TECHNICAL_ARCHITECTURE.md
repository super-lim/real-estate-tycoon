# TECHNICAL_ARCHITECTURE.md

REAL ESTATE TYCOON : CITY EMPIRE — 기술 아키텍처
최종 갱신: 2026-12-18 · 상태: 5단계(핵심 루프) 구현 완료

---

## 1. 핵심 기술 결정 (Decision Log)

| # | 결정 | 이유 | 대안 / 재검토 시점 |
|---|------|------|-------------------|
| D-01 | **Godot 4.8 stable**, GDScript only | 2026-12 기준 최신 안정판 (초기엔 4.5.1로 잘못 판단 → 2026-12-16 4.8로 업그레이드, 전체 테스트 재통과). C#은 Godot 4 웹 내보내기 미지원 → 웹 출시를 위해 GDScript 고정 | 새 안정판 출시 시 업그레이드 검토 (테스트 통과 확인 후) |
| D-02 | **렌더러: GL Compatibility (전 플랫폼 공통)** | 웹은 WebGL2(Compatibility)만 지원. 한 가지 렌더러로 통일하면 "웹에서만 다르게 보이는" 문제를 원천 차단. 로우폴리 스타일라이즈드 그래픽에는 충분 | 네이티브 앱 출시 시 Mobile 렌더러로 고품질 옵션 추가 검토 (10단계) |
| D-03 | **로직/표현 완전 분리**: `src/core`는 Node·씬에 의존하지 않는 순수 GDScript(RefCounted) | 헤드리스 자동 테스트 가능, 서버 측 재구현(검증) 시 1:1 대응 가능 | — |
| D-04 | **모든 밸런스 수치는 `data/balance/*.json`** | 하드코딩 금지 원칙. JSON은 Godot·Supabase(TypeScript/SQL) 양쪽에서 동일하게 읽을 수 있음 | Godot Resource(.tres)는 서버에서 못 읽으므로 배제 |
| D-05 | **커맨드 패턴**: 모든 경제 행동은 `Command`(BuyLot, StartConstruction, …)로 표현하고 `GameService`가 검증·실행 | 지금은 로컬에서 실행, 나중에 같은 커맨드를 서버 RPC로 전송만 하면 됨 → 서버 전환 비용 최소화 | — |
| D-06 | **시간 기반(타임스탬프) 시뮬레이션**, 틱 누적 방식 금지 | "건설 종료 시각", "마지막 정산 시각"만 저장 → 오프라인 수익과 온라인 수익이 같은 공식. 서버 검증이 쉬움 | — |
| D-07 | **화폐는 int(64-bit)** | float 오차로 인한 돈 복사/소실 방지. GDScript int는 64비트(최대 9.2×10¹⁸) | — |
| D-08 | **시간 출처 추상화 (`GameClock`)** | 로컬 모드: 시스템 시각 + 역행 감지. 서버 모드: 서버 시각 오프셋. 클라이언트 시각만으로 보상 확정 금지 | — |
| D-09 | **3D 에셋: 모듈형 키트** (층·외벽·지붕 파츠 조합) + 팔레트 텍스처 1장 공유 | 건물 12종 × 10레벨 = 120개 모델을 만들지 않고 파츠 조합으로 생성. 머티리얼 공유로 드로우콜 절감 | MVP는 코드 생성 메시로 시작 → 4~7단계에서 Blender/CC0 키트 .glb로 교체 |
| D-10 | **백엔드: Supabase** (Auth + Postgres + RLS + RPC + Edge Functions) | 1인 개발에 적합한 관리형 서비스. 경제 거래는 Postgres RPC(원자적 트랜잭션), 영수증 검증은 Edge Function(비밀키 보관) | — |
| D-11 | **자체 경량 테스트 러너** (`tests/run_tests.gd`) | 외부 애드온 의존 없이 `godot --headless`로 CI 실행 가능 | 테스트 규모가 커지면 GUT(MIT) 도입 검토 |
| D-12 | **로컬라이제이션: 한국어 기본, 문자열 키 사용** (Godot TranslationServer + CSV) | UI에 한국어를 직접 박지 않아야 영어 출시가 쉬움 | — |

---

## 2. 계층 구조

```
┌──────────────────────────────────────────────────────────────┐
│ Presentation (Node/Scene)                                    │
│  src/world  : 3D 도시, 카메라, 토지/건물 비주얼, 선택       │
│  src/ui     : HUD, 패널, 테마, 컴포넌트                      │
│      ▲ 시그널(EventBus) 구독만 / 커맨드 발행만               │
├──────┼───────────────────────────────────────────────────────┤
│ Application (Autoload 싱글톤)                                │
│  GameService : 커맨드 수신 → Backend로 전달 → 상태 갱신 알림 │
│  GameClock   : 신뢰 가능한 현재 시각                         │
│  EventBus    : 전역 시그널                                   │
│  SaveService : 로컬 저장/불러오기 (버전·마이그레이션)        │
│  DataRegistry: JSON 로드 + 스키마 검증                       │
├──────┼───────────────────────────────────────────────────────┤
│ Backend 인터페이스 (src/net)                                 │
│  LocalBackend    : core 규칙을 로컬에서 실행 (MVP)           │
│  SupabaseBackend : 같은 커맨드를 서버 RPC로 전송 (8단계)     │
├──────┼───────────────────────────────────────────────────────┤
│ Core (순수 로직, Node 의존 0) src/core                       │
│  models   : PlayerState, LotState, BuildingState, Wallet …   │
│  sim      : RentCalculator, ConstructionRules, Valuation …   │
│  commands : 커맨드 정의 + 검증 → Result(ok/err, delta)       │
│  data     : 밸런스 데이터 타입                               │
└──────────────────────────────────────────────────────────────┘
        ▲ 읽기 전용
   data/balance/*.json   ←── 서버(Supabase)도 같은 파일을 사용
```

**의존성 규칙 (위반 금지)**
1. `core`는 `world`/`ui`/`autoload`/`net`을 참조하지 않는다.
2. `ui`와 `world`는 상태를 직접 수정하지 않는다. `GameService.execute(command)`만 호출한다.
3. `world`(3D)와 `ui`(2D)는 서로를 직접 참조하지 않는다. `EventBus`로 통신한다 (예: `lot_selected(lot_id)`).
4. 수치는 오직 `DataRegistry`를 통해서만 얻는다.

---

## 3. 폴더 구조

```
real-estate-tycoon/
├─ project.godot
├─ *.md                       # 프로젝트 문서 (루트)
├─ docs/                      # 보조 문서 (UI/UX 디자인 시스템 등)
├─ data/
│  ├─ balance/                # economy.json, buildings.json, districts.json,
│  │                          # lots.json, building_visuals.json (construction_firms.json 6단계)
│  ├─ quests/                 # quests.json (튜토리얼·일일 미션·출석, 5단계)
│  └─ products/               # 상점 상품 정의 (플랫폼별 SKU 매핑)
├─ src/
│  ├─ core/{models,sim,commands,data}
│  ├─ autoload/               # GameService, GameClock, EventBus, SaveService, DataRegistry
│  ├─ net/                    # Backend 인터페이스, LocalBackend, SupabaseBackend
│  ├─ platform/               # Ads/IAP/Auth 인터페이스 + Mock 구현, 플랫폼 감지
│  ├─ world/                  # City.tscn, CameraRig, LotNode, BuildingVisualBuilder
│  └─ ui/{theme,hud,panels,components}
├─ assets/{models,materials,textures,fonts,audio}  + ASSET_LICENSES.md
├─ tests/
│  ├─ run_tests.gd            # 헤드리스 테스트 러너
│  ├─ unit/                   # core 단위 테스트
│  └─ vectors/                # GDScript·서버 공통 골든 테스트 케이스(JSON)
├─ tools/                     # run_tests.sh, export_web.sh 등
└─ server/supabase/{migrations,functions}
```

씬(.tscn)과 스크립트(.gd)는 기능 단위로 같은 폴더에 둔다 (예: `src/world/camera/CameraRig.tscn` + `CameraRig.gd`).

---

## 4. 핵심 데이터 모델 (저장 대상)

```
PlayerState
  version: int                 # 저장 포맷 버전 (마이그레이션용)
  wallet: { cash: int, premium: int }
  company: { name, grade, xp, reputation }
  lots: Dictionary[lot_id → LotState]
  stats: { total_rent_earned, total_spent, buildings_built, … }
  tutorial_index: int          # 현재 튜토리얼 퀘스트 순번 (5단계)
  daily: { day, missions[{id, stat, target, base, reward, claimed}], bonus_claimed }
                               # base = 미션 생성 시점의 통계값 → 진행도 = 현재 통계 − base
  attendance: { last_day, slot }
  last_seen_at: int            # unix sec (서버 모드에서는 서버 시각)

LotState
  lot_id: String               # data/balance/lots.json의 ID
  owned: bool
  purchased_at, purchase_price: int
  building: BuildingState | null
  rent_collected_total: int    # 이 필지에서 받은 누적 임대료 (투자 성과 표시, 5단계)

BuildingState
  building_type: String        # "small_shop" …
  level: int (1..10)
  status: "constructing" | "upgrading" | "operating"
  job_started_at, job_ends_at: int    # 건설/업그레이드 진행
  rent_settled_at: int                # 마지막 정산 시각
  rent_buffer: int                    # 미수령 임대료 (상한 = 누적 한도)
  rent_carry_milli: int               # 1원 미만 잔여분 (1/1000 단위 정수)
  invested_total: int                 # 누적 투자액 (가치 산정·매각용)
```

**저장 원칙**: 남은 시간·초당 수익 같은 "파생 값"은 저장하지 않는다. 항상 `(state, data, now)`로부터 계산한다.

---

## 5. 시간·정산 모델 (4단계 구현: `src/core/sim/Settlement.gd`)

```
accrue(building, until):                       # 정수 연산만 사용 → 서버와 결과 일치
    if status == constructing or until <= rent_settled_at: return 0
    cap = rate_milli_per_hour × offline_cap_hours / 1000          # 원
    elapsed = until − rent_settled_at ; rent_settled_at = until
    if rent_buffer >= cap: carry = 0 ; return 0                    # 가득 찬 동안의 임대는 사라짐
    units = carry + min(elapsed, cap_hours×3600+1) × rate_milli_per_hour
    gain = units / 3,600,000 ; carry = units % 3,600,000           # 1원 미만 끝수 보관
    if rent_buffer + gain >= cap: gain = cap − rent_buffer ; carry = 0
    rent_buffer += gain
```

- `rate_milli_per_hour = round(순임대/시간 × 1000)`. 끝수를 보관하므로 **1초씩 정산하든 한 번에 정산하든 결과가 같다** (단위 테스트로 보장).
- `CommandProcessor.tick(now)` 순서: 신축 준공(임대는 준공 시각부터) → 업그레이드 완료(완료 시각까지 이전 레벨로 정산 후 level+1) → now 까지 정산 → 회사 등급.
- 업그레이드 중에도 현재 레벨 임대가 쌓인다. 신축 공사 중에는 쌓이지 않는다.
- 같은 now 로 여러 번 tick 해도 결과가 같다. GameService 는 0.5초마다 tick 하지만 상태 변화 이벤트가 없으면 저장·UI 재구성을 하지 않는다 (금액 표시는 각 UI가 직접 읽음).
- 정산 결과는 타임스탬프로 언제든 재계산되므로 저장이 늦어도 수익은 사라지지 않는다. 30초 주기 저장은 "마지막 접속 시각"을 최신으로 유지하기 위함.
- 건설 완료는 `now >= job_ends_at` 비교로 판정 (타이머 노드 의존 X).
- **시간 조작 방어 (로컬 모드)**: `GameClock`은 마지막 신뢰 시각을 저장하고, 시스템 시각이 역행하면 그 이전 시각으로 고정한다. 앞당기기는 막을 수 없지만 이득은 건물당 버퍼 한도(8h)로 제한된다. 로컬 모드는 근본적으로 조작 가능하므로 **결제·순위가 붙기 전에 반드시 서버 모드(8단계)로 전환**한다.
- **서버 모드**: 접속 시 서버 시각을 받아 오프셋 보정. 보상 확정(정산·건설 완료·수령)은 서버 RPC에서 `now()`로 수행.

---

## 6. 커맨드 흐름

```
UI 버튼 → GameService.execute({"type": "collect_rent", "lot_id": "OLD-01"})
        → GameBackend.execute(state, data, cmd, now)
            LocalBackend    : CommandProcessor.execute = tick(now) → check → apply → tick(now)
            SupabaseBackend : rpc(cmd) → 서버가 같은 순서로 검증·적용 → 새 상태 반환 (8단계)
        → CommandResult { ok, error_code, params, events[] }
        → GameService: 이벤트 → EventBus.game_event, 저장, EventBus.state_changed
        → UI·3D 갱신
```

| 커맨드 | 인자 | 주요 검증 (실패 코드) |
|--------|------|----------------------|
| `buy_lot` | lot_id | 존재, 미보유, 현금 |
| `start_construction` | lot_id, building_type | 보유, 빈 땅, 허용 종류, 해금, 슬롯, 현금 |
| `start_upgrade` | lot_id | 보유, 건물 있음(`ERR_NO_BUILDING`), 진행 중 아님(`ERR_BUILDING_BUSY`), 최고 레벨(`ERR_MAX_LEVEL`), 슬롯, 현금 |
| `collect_rent` | lot_id | 보유, 건물 있음, 받을 금액(`ERR_NOTHING_TO_COLLECT`) |
| `collect_all` | — | 받을 금액 |
| `sell_lot` | lot_id | 보유, 등급 기능(`ERR_FEATURE_LOCKED`), 진행 중 아님 |
| `rebuild` | lot_id, building_type | 보유, 건물 있음, 등급 기능, 진행 중 아님, 다른 종류(`ERR_SAME_BUILDING`), 허용·해금, 슬롯, 현금 |
| `claim_quest` | quest_id | 현재 튜토리얼(`ERR_QUEST_NOT_ACTIVE`), 달성(`ERR_QUEST_NOT_DONE`) |
| `claim_daily` | index | 달성, 미수령(`ERR_ALREADY_CLAIMED`) |
| `claim_daily_bonus` | — | 3개 모두 수령, 미수령 |
| `claim_attendance` | — | 오늘 미수령 |

tick 은 날짜가 바뀌면 `Quests.ensure_daily` 로 일일 미션을 새로 만들고 `daily_refreshed` 이벤트를 낸다.
일일 미션은 (날짜 번호, 플레이어 시드)로 LCG `(x × 1103515245 + 12345) mod 2^31` 를 돌려 고른다 → 8단계 서버가 같은 결과를 재현할 수 있음.
보상 금액(`reward_hours`)은 수령 시점의 시간당 순수익으로 계산한다.

검증 실패 시 커맨드는 상태를 바꾸지 않지만, 그 직전 tick 으로 반영된 시간 경과(준공 등)는 유지되고 이벤트로 보고된다.
에러 메시지는 `ErrorCodes.MESSAGES_KO` (다국어 지원 시 번역 키로 전환).

---

## 7. 3D 렌더링 및 성능 전략

| 항목 | 방침 |
|------|------|
| 머티리얼 | 건물 전체가 **팔레트 아틀라스 1장 + 공용 셰이더** 사용 (UV로 색 선택). 야간 창문 발광은 셰이더 파라미터 |
| 메시 재사용 | 모듈 파츠(1층 상가부, 기준층, 지붕, 옥상 설비)를 레벨별 층수로 쌓음 |
| 인스턴싱 | 가로수·가로등·차량 등 반복 오브젝트는 `MultiMeshInstance3D` |
| 그림자 | DirectionalLight 1개, 그림자 거리 제한, 저사양 프리셋에서 끔 |
| LOD | Godot 자동 메시 LOD + 원거리 visibility range. 작은 소품은 원거리에서 숨김 |
| 품질 프리셋 | Low / Medium / High (그림자, MSAA, 렌더 스케일, 소품 밀도). 모바일 웹 기본 Low |
| 목표 | PC 웹 60fps · 중급 모바일 30fps 이상 · 드로우콜 < 150 (MVP 구역 기준) |

---

## 8. 입력 (PC + 터치 공통)

`CameraRig`이 입력 이벤트를 추상 동작으로 변환한다.

| 동작 | 마우스 | 터치 |
|------|--------|------|
| 이동(Pan) | 좌클릭 드래그 / WASD | 한 손가락 드래그 |
| 회전 | 우클릭 드래그 / Q·E | 두 손가락 회전 |
| 줌 | 휠 | 핀치 |
| 선택 | 클릭 (드래그 아님) | 탭 (이동 거리 < 임계값) |

선택은 카메라 레이캐스트 → `LotNode`(StaticBody3D, 전용 충돌 레이어) 판별.

---

## 9. 백엔드 (Supabase) 개요 — 8단계에서 구현

- **Auth**: 익명 로그인으로 즉시 시작 → 이메일/Google/Apple 계정 연동 (진행 데이터 유지)
- **테이블**: `profiles`, `player_wallets`, `player_properties`, `player_progress`, `player_inventory`, `purchase_history`, `game_events`, `command_log`(감사 로그)
- **RLS**: 모든 테이블 `user_id = auth.uid()`인 행만 SELECT 허용. **클라이언트의 직접 INSERT/UPDATE 금지** → 쓰기는 `SECURITY DEFINER` RPC 함수로만
- **경제 RPC**: `buy_lot`, `start_construction`, `collect_rent`, `upgrade_building`, `sell_building` … 한 트랜잭션에서 검증+적용
- **Edge Functions**: Google Play / App Store / 웹 결제 영수증 검증, 환불 웹훅 (비밀키는 Supabase Secrets에만 저장)
- **규칙 일치 보장**: `tests/vectors/*.json` 골든 케이스를 GDScript 테스트와 서버 테스트가 함께 사용
- 클라이언트에는 **anon key만** 포함 (공개 가능 키). Service Role Key는 절대 포함하지 않음

---

## 10. 저장 (MVP)

- 경로: `user://save/slot_0.json` (+ 직전 저장본 `.bak` 유지)
- 저장 순서: 기존 본 파일이 정상이면 `.bak`으로 복사 → 본 파일에 직접 기록. 불러올 때 본 파일이 손상됐으면 `.bak` 사용
  - 임시 파일 + 이름 변경 방식은 쓰지 않는다: Godot 웹은 **파일을 닫을 때만** IndexedDB 동기화를 예약하므로 이름 변경은 반영되지 않는다 (3단계에서 실측)
- `version` 필드 + 마이그레이션 함수 체인 (`SaveCodec`, 현재 version 1)
- 자동 저장: 커맨드 성공 직후, 완공 등 상태 변화 시, 창 닫기·앱 일시정지·포커스 이탈 시
- 웹 빌드에서 `user://`는 IndexedDB에 저장됨 (브라우저 데이터 삭제 시 소실 → 클라우드 저장 필요성 안내)

---

## 11. 플랫폼 서비스 추상화

`src/platform`에 인터페이스를 두고 플랫폼별 구현을 주입한다.

| 서비스 | 인터페이스 | MVP | 출시 구현 후보 |
|--------|-----------|-----|---------------|
| 광고 | `AdsService` | `MockAds` (가짜 3초 광고) | Android/iOS: AdMob Godot 플러그인 · 웹: Google H5 Games Ads(승인 필요) 또는 배포 포털 SDK |
| 결제 | `IapService` | `MockIap` | Android: Google Play Billing 플러그인 · iOS: StoreKit 플러그인 · 웹: PG(포트원 등) |
| 인증 | `AuthService` | 게스트 로컬 | Supabase Auth |

플러그인은 각 단계에서 **라이선스와 Godot 4.8 호환성을 확인한 뒤** 도입한다.

---

## 12. 테스트 · 품질

- `tools/run_tests.sh` → `godot --headless --path . -s tests/run_tests.gd` (실패 시 exit code ≠ 0)
- core는 단위 테스트 필수 (정산, 건설, 업그레이드, 저장 왕복, 시간 역행)
- 데이터 검증 테스트: 모든 JSON이 스키마·참조 무결성(존재하지 않는 건물 ID 등)을 만족하는지
- 경제 시뮬레이션 스크립트 (`tools/sim_economy.gd`): 가상 플레이어로 N시간 플레이 → 자산 곡선 CSV 출력 (밸런스 검증용)
- GitHub Actions: push 시 헤드리스 테스트 + 웹 내보내기 (4단계 이후)

---

## 13. 빌드 · 배포

| 대상 | 방식 | 비고 |
|------|------|------|
| PC/모바일 웹 | Godot Web export (**스레드 끔**) | 스레드를 끄면 COOP/COEP 헤더 불필요 → 정적 호스팅 어디서나 가능. wasm ≈ 수십 MB → 로딩 화면·압축(brotli) 필요 |
| Android | Godot Android export (Gradle build) | AAB, Play Billing 플러그인 |
| iOS | Godot iOS export → Xcode | **Mac + Xcode + Apple Developer 계정 필요** (이 클라우드 환경에서 불가) |

알려진 위험: iOS Safari의 WebGL/메모리 제약, 모바일 브라우저 오디오 정책, 웹 빌드 초기 로딩 크기. → 10단계에서 실기기 검증.

---

## 14. 구현 현황 (5단계 기준)

### 오토로드 (순서 중요: 위가 먼저 생성됨)
| 이름 | 파일 | 역할 |
|------|------|------|
| EventBus | `src/autoload/EventBus.gd` | `lot_hovered`, `lot_selected`, `selection_cleared`, `state_changed`, `game_event(event)`, `toast(text, kind)`, `offline_report(report)`, `select_lot_requested(lot_id)` |
| DataRegistry | `src/autoload/DataRegistry.gd` | `GameData` 로드·검증 (오류는 push_error) |
| GameClock | `src/autoload/GameClock.gd` | `TrustedClock` 래퍼: `now()`, 역행 감지, 개발용 시간 이동(디버그 빌드만) |
| SaveService | `src/autoload/SaveService.gd` | 저장·불러오기·`.bak` 복구, `--save-slot=` 로 슬롯 변경 |
| GameService | `src/autoload/GameService.gd` | 게임 상태 단일 소유자. `execute(cmd)` → 백엔드 실행 → 이벤트 → 저장. 0.5초마다 `tick` (완공·정산), 30초마다 저장, 불러올 때 `offline_report` 작성 |
| ViewSettings | `src/autoload/ViewSettings.gd` | 그래픽 품질·시간대 (DataRegistry 사용 → 반드시 뒤에 위치) |

### 상태 변경 흐름 (3단계)
UI 버튼 → `GameService.execute({"type": "buy_lot", "lot_id": ...})` → `LocalBackend` → `CommandProcessor.execute` (검증 → 적용) →
`EventBus.game_event` / `state_changed` → `City`(3D 동기화)·`TopBar`·`LotPanel`·`ToastStack` 갱신 → `SaveService.save_state`.
버튼 활성화 여부는 `GameService.check(cmd)`(검증만)로 판단하고, 불가 사유(`ErrorCodes`의 한국어 메시지)를 버튼 아래 표시한다.
world·ui는 서로 직접 참조하지 않는다.

### 주요 클래스
| 계층 | 클래스 | 파일 |
|------|--------|------|
| core | `GameData`, `CityLayout`, `JsonData`, `SaveCodec`, `Format` | `src/core/data`, `src/core/util` |
| core/models | `PlayerState`, `LotState`, `BuildingState` | `src/core/models` |
| core/sim | `RentMath`, `Settlement`(정산·버퍼), `UpgradeMath`, `Progression`(등급·혜택), `Quests`(튜토리얼·일일 미션·출석), `OfflineReport`, `TrustedClock` | `src/core/sim` |
| core/commands | `CommandProcessor`, `CommandResult`, `ErrorCodes` | `src/core/commands` |
| net | `GameBackend`(인터페이스), `LocalBackend` | `src/net` |
| world/render | `MeshKit`(프리미티브), `CityMaterials`(공유 머티리얼), `BuildingVisualBuilder` | `src/world/render` |
| world/city | `City`(조립), `CityGrid`(외곽 확장), `CityMeshBuilder`, `PropScatter`, `CityEnvironment` | `src/world/city` |
| world | `LotNode`, `CameraRig`, `SelectionController` | `src/world/lot`, `src/world/camera` |
| ui | `UiTokens`, `AppTheme`, `GameHud`, `TopBar`, `ToastStack`, `CollectAllButton`, `QuestDock`, `LotPanel`, `MissionsPanel`, `CompanyPanel`, `OfflinePopup`, `DebugOverlay` | `src/ui` |
| ui/components | `ModalPanel`(공통 모달: 어두운 배경·제목·닫기·스크롤), `ConfirmModal`(되돌릴 수 없는 행동 확인) | `src/ui/components` |
| dev | `DevCommandLine` (자동 검증용 명령줄 옵션) | `src/dev` |

### 렌더링 구조
- 정적 지오메트리는 4개의 병합 메시: 지면(보도·도로표시·공원), 기존 건물(플레이 영역), 외곽 건물, 필지별 메시
- 모든 메시가 셰이더 1개(`city_body.gdshader`) 공유. 색 = 정점 색, 정점 알파 < 1 = 유리(야간 발광량)
- 가로수·가로등 = MultiMesh 2개. 품질 프리셋은 `visible_instance_count`로 밀도 조절
- 물리 레이어 2 = 필지 선택 전용 (`LotNode.COLLISION_LAYER`)

### 좌표계
- 1타일 = 10m, 플레이 영역 중심 = 월드 원점, 셀 (x, z) → 월드 (+X, +Z)
- 건물 메시의 로컬 +Z = 필지 정면(가장 많이 접한 도로 방향, `CityLayout.lot_front`)

### 테스트·도구
| 명령 | 내용 |
|------|------|
| `tools/run_tests.sh` | 단위 테스트(`tests/unit`) + 모든 통합 테스트(`tests/integration/*.gd`, 각자 별도 저장 슬롯) |
| `tools/smoke_test.sh` | 메인 씬을 헤드리스로 60프레임 실행, 스크립트 오류 검사 |
| `tools/screenshot.sh out.png [--newgame --cash= --do=buy:LOT,build:LOT:type,upgrade:LOT,collect:LOT,collectall,sell:LOT,rebuild:LOT:type,claim,attend,advance:초,away:초 --open=missions\|company --tod= --quality= --cam= --select=]` | Xvfb 에서 실제 렌더링 후 캡처 (Linux) |
| `tools/export_web.sh [debug\|release]` | `build/web/` 웹 빌드 |
| `godot --headless --path . -s tools/sim_economy.gd -- [--profile= --hours= --set=키=값,...]` | 경제 시뮬레이터 → `build/sim/economy_<프로필>.csv` + 마일스톤 요약 |

**주의 (Godot 동작)**: `godot -s 스크립트`로 실행하는 스크립트는 오토로드 등록 **전에** 컴파일된다.
그런 스크립트(테스트 러너 등)에서는 오토로드 이름이나 오토로드를 참조하는 클래스 타입(`City` 등)을 직접 쓰지 말고 `root.get_node("ViewSettings")`처럼 접근한다.

### 웹 빌드 메모
- 스레드 끔 → COOP/COEP 헤더 불필요. `data/*.json`은 `include_filter`로 포함 (빠지면 데이터 로드 실패)
- 현재 크기 (4.8): wasm 32MB, pck 5.5MB (대부분 글꼴). 10단계에서 글꼴 서브셋·brotli 적용
