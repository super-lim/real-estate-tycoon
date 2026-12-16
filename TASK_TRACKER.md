# TASK_TRACKER.md

REAL ESTATE TYCOON : CITY EMPIRE — 작업 추적
최종 갱신: 2026-12-16

상태: ⬜ 대기 · 🔄 진행 중 · ✅ 완료 · ⏸ 보류 · ❌ 취소

---

## 1단계: 프로젝트 분석 및 설계

| ID | 작업 | 상태 | 비고 |
|----|------|------|------|
| T-101 | 개발 환경 점검 | ✅ | 클라우드 컨테이너(Linux x86_64)에 Godot 4.5.1 헤드리스 설치·동작 확인 |
| T-102 | 프로젝트 골격 생성 (`project.godot`, 폴더, .gitignore) | ✅ | Compatibility 렌더러, 1280×720 기준 + expand. 헤드리스 import 오류 0 |
| T-103 | 기술 아키텍처 | ✅ | TECHNICAL_ARCHITECTURE.md |
| T-104 | GDD | ✅ | GAME_DESIGN_DOCUMENT.md |
| T-105 | 경제 밸런스 v0.1 | ✅ | ECONOMY_BALANCE.md — `rent_time_scale` 사용자 확인 필요 |
| T-106 | 수익화 계획 | ✅ | MONETIZATION_PLAN.md |
| T-107 | UI/UX 디자인 시스템 | ✅ | docs/UI_UX_DESIGN_SYSTEM.md |
| T-108 | 로드맵 | ✅ | DEVELOPMENT_ROADMAP.md |
| T-109 | **사용자 승인** | ⬜ | 아래 "결정 필요 사항" 확인 후 2단계 착수 |
| T-110 | GitHub 원격 저장소 연결 | ⬜ | 사용자가 저장소 생성 → 이 세션에 연결 → push (클라우드 컨테이너는 임시 환경) |

### 결정 필요 사항 (사용자)
1. 경제 속도 계수 `rent_time_scale` = 60 (첫 건물 회수 약 1.7시간)으로 시작해도 되는가?
2. GitHub 저장소 이름 / 공개 여부
3. 2단계 3D 그래픽: 코드 생성 임시 모델로 시작 → 7단계에서 최종 에셋 교체, 이 방식에 동의하는가?

---

## 2단계: 3D 도시 프로토타입 (승인 후 착수)

목표: **PC 웹 브라우저에서 돌아가는 구도심 1구역** — 도로, 필지 10개, 임시 건물, 카메라 조작, 필지 선택.
경제 로직은 아직 없다 (3단계부터).

| ID | 작업 | 산출물 | 완료 기준 | 상태 |
|----|------|--------|----------|------|
| T-201 | 테스트 러너 + 실행 스크립트 | `tests/run_tests.gd`, `tools/run_tests.sh` | 헤드리스 실행, 실패 시 exit 1, 샘플 테스트 통과 | ⬜ |
| T-202 | 구역 레이아웃 데이터 + 파서 | `data/balance/districts.json`(그리드: 도로/필지/공원), `src/core/data/CityLayout.gd` | 그리드↔월드 좌표 변환·필지 10개 추출 단위 테스트 통과 | ⬜ |
| T-203 | 도시 씬 기본 환경 | `src/world/City.tscn`: WorldEnvironment, 태양광+그림자, 하늘, 지면 | 헤드리스 로드 오류 0, 스크린샷 확인 | ⬜ |
| T-204 | 도로·보도 생성 | `RoadBuilder.gd` (레이아웃 → 도로 메시, 교차로, 차선 표시) | 레이아웃 JSON 변경만으로 도로 배치 변경됨 | ⬜ |
| T-205 | 필지 노드 | `LotNode.tscn` (부지 베이스, 경계석, 판매 표지판, 충돌체) | 10필지가 데이터 위치에 생성 | ⬜ |
| T-206 | 임시 건물 비주얼 빌더 | `BuildingVisualBuilder.gd` + `data/balance/building_visuals.json` (층수/색/지붕 규칙) | 5종 × 레벨 1/5/10이 명확히 구분되는 쇼케이스 씬 | ⬜ |
| T-207 | 카메라 리그 | `CameraRig.tscn` (이동·회전·줌·경계·관성) | 마우스·키보드·터치(두 손가락) 조작, 경계 밖 이탈 불가 | ⬜ |
| T-208 | 선택 시스템 | 레이캐스트 선택, 호버/선택 하이라이트, `EventBus.lot_selected` | 클릭과 드래그 구분, 선택 필지 ID가 디버그 라벨에 표시 | ⬜ |
| T-209 | 소품·품질 프리셋 | 가로수·가로등 `MultiMeshInstance3D`, Low/Med/High | 프리셋 전환 시 드로우콜 변화 확인 | ⬜ |
| T-210 | 시간대 조명 (시각 전용) | 낮/저녁/밤 조명 프리셋, 야간 창문 발광 | 토글 동작 | ⬜ |
| T-211 | 성능 오버레이 + 웹 빌드 | FPS·드로우콜 표시, `tools/export_web.sh` | 웹 빌드가 Chromium에서 실행되고 스크린샷 확보 | ⬜ |
| T-212 | 문서·커밋 | CHANGELOG, 본 문서 갱신, Git 커밋 | 문서와 코드 일치 | ⬜ |

**2단계 성능 예산**: 드로우콜 < 150, 삼각형 < 150k, PC 웹 60fps.

---

## 3단계 이후 (요약 — 상세는 착수 시 작성)

- 3단계: DataRegistry(JSON 로드·검증), GameClock, GameService+커맨드(BuyLot/StartConstruction), LocalBackend, SaveService, 토지 정보·건설 패널
- 4단계: 임대 정산·수령, 유지비, 업그레이드(시각 변화·애니메이션), 자산 HUD, 오프라인 정산 팝업, `tools/sim_economy.gd`

## Backlog (아이디어 보관 — MVP 이후)

- 보행자·차량 (성능 확인 후)
- 건물 철거·재건축
- 사옥 시스템
- 날씨 효과
