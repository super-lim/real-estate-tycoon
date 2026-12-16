# TASK_TRACKER.md

REAL ESTATE TYCOON : CITY EMPIRE — 작업 추적
최종 갱신: 2026-12-16 (2단계 완료)

상태: ⬜ 대기 · 🔄 진행 중 · ✅ 완료 · ⏸ 보류 · ❌ 취소

---

## 1단계: 프로젝트 분석 및 설계

| ID | 작업 | 상태 | 비고 |
|----|------|------|------|
| T-101 | 개발 환경 점검 | ✅ | 클라우드 컨테이너(Linux x86_64)에 Godot 헤드리스 설치·동작 확인 (4.5.1로 시작 → 4.8로 업그레이드) |
| T-102 | 프로젝트 골격 생성 (`project.godot`, 폴더, .gitignore) | ✅ | Compatibility 렌더러, 1280×720 기준 + expand. 헤드리스 import 오류 0 |
| T-103 | 기술 아키텍처 | ✅ | TECHNICAL_ARCHITECTURE.md |
| T-104 | GDD | ✅ | GAME_DESIGN_DOCUMENT.md |
| T-105 | 경제 밸런스 v0.1 | ✅ | ECONOMY_BALANCE.md — `rent_time_scale` 사용자 확인 필요 |
| T-106 | 수익화 계획 | ✅ | MONETIZATION_PLAN.md |
| T-107 | UI/UX 디자인 시스템 | ✅ | docs/UI_UX_DESIGN_SYSTEM.md |
| T-108 | 로드맵 | ✅ | DEVELOPMENT_ROADMAP.md |
| T-109 | **사용자 승인** | ✅ | 2026-12-16 승인: rent_time_scale=60, 2단계 착수 |
| T-110 | GitHub 원격 저장소 연결 | ⬜ | 사용자가 저장소 생성 → 이 세션에 연결 → push (클라우드 컨테이너는 임시 환경) |

### 결정 사항
1. ✅ `rent_time_scale` = 60 확정 (2026-12-16)
2. ⬜ GitHub 저장소 이름 / 공개 여부 — **미정 (작업물이 아직 클라우드 컨테이너에만 있음)**
3. ✅ 2단계는 코드 생성 모델로 진행 (승인과 함께 착수)

---

## 2단계: 3D 도시 프로토타입 — ✅ 완료 (2026-12-16)

목표: **PC 웹 브라우저에서 돌아가는 구도심 1구역** — 도로, 필지 10개, 임시 건물, 카메라 조작, 필지 선택.
경제 로직은 없다 (3단계부터).

| ID | 작업 | 산출물 | 완료 기준 | 상태 |
|----|------|--------|----------|------|
| T-201 | 테스트 러너 + 실행 스크립트 | `tests/run_tests.gd`, `tests/TestCase.gd`, `tools/run_tests.sh` | 헤드리스 실행, 실패 시 exit 1 | ✅ 실패 테스트로 exit 1 확인 |
| T-202 | 구역 레이아웃 데이터 + 파서 | `data/balance/districts.json`, `lots.json`, `src/core/data/CityLayout.gd`, `GameData.gd` | 좌표 변환·필지 10개 추출 단위 테스트 | ✅ |
| T-203 | 도시 씬 기본 환경 | `src/world/city/CityEnvironment.gd` (하늘·태양·그림자·안개) | 로드 오류 0, 스크린샷 확인 | ✅ |
| T-204 | 도로·보도 생성 | `CityMeshBuilder.gd` (보도 슬래브, 중앙선, 횡단보도, 공원) | JSON 레이아웃만으로 배치 변경 | ✅ |
| T-205 | 필지 노드 | `src/world/lot/LotNode.gd` (부지, 판매 표지판, 하이라이트, 충돌체) | 10필지 생성 | ✅ |
| T-206 | 임시 건물 비주얼 빌더 | `BuildingVisualBuilder.gd` + `data/balance/building_visuals.json` + 쇼케이스 씬 | 5종 × Lv 1/4/7/10 구분 | ✅ `docs/screenshots/phase2_showcase.png` |
| T-207 | 카메라 리그 | `src/world/camera/CameraRig.gd` | 마우스·키보드·터치·핀치, 경계 제한 | ✅ 통합 테스트 |
| T-208 | 선택 시스템 | `SelectionController.gd`, `EventBus.lot_selected` | 클릭/드래그 구분, UI 클릭 차단 | ✅ 통합 테스트 |
| T-209 | 소품·품질 프리셋 | 가로수·가로등 MultiMesh, `data/config/graphics.json` | 프리셋 전환 동작 | ✅ |
| T-210 | 시간대 조명 | 낮/저녁/밤 + 창문·간판·가로등 발광 | 토글 동작 | ✅ |
| T-211 | 성능 오버레이 + 웹 빌드 | `DebugOverlay.gd`, `tools/export_web.sh`, `export_presets.cfg` | Chromium 실행·스크린샷 | ✅ `docs/screenshots/phase2_web_night.png` |
| T-212 | 문서·커밋 | 문서 갱신, Git 커밋 | 문서와 코드 일치 | ✅ |

**검증 결과**
- 단위 테스트 18개 + 입력 통합 테스트 19개 체크 모두 통과 (`tools/run_tests.sh`)
- 헤드리스 스모크 테스트 통과 (`tools/smoke_test.sh`)
- 웹 빌드가 Chromium(WebGL 2.0)에서 실행되고, 데이터 로드·드래그·시간대 키 동작 확인
- 렌더링 부하 (기본 카메라, 건물 미리보기 9채 배치 시): 중간 품질 드로우콜 약 60~80 / 폴리곤 약 10~11만 ✅ · 높음 품질 폴리곤 약 17만 (그림자 패스 포함, 예산 15만 초과 — 7단계에서 최적화)

**검증하지 못한 것 (중요)**
- ❗ **실제 FPS**: 클라우드 환경은 GPU 없이 소프트웨어 렌더링(4~5fps)이라 60fps 목표는 확인 불가. → 사용자 PC 브라우저/실기기에서 확인 필요 (T-213)
- 실제 터치 기기 조작감 (이벤트 주입 테스트로 로직만 검증)

| ID | 작업 | 상태 |
|----|------|------|
| T-213 | 사용자 PC·모바일 브라우저에서 FPS·조작감 확인 | ⬜ (사용자 확인 필요) |

## 3단계 이후 (요약 — 상세는 착수 시 작성)

- 3단계: DataRegistry(JSON 로드·검증), GameClock, GameService+커맨드(BuyLot/StartConstruction), LocalBackend, SaveService, 토지 정보·건설 패널
- 4단계: 임대 정산·수령, 유지비, 업그레이드(시각 변화·애니메이션), 자산 HUD, 오프라인 정산 팝업, `tools/sim_economy.gd`

## Backlog (아이디어 보관 — MVP 이후)

- 카메라와 고층 건물 겹침: 가까운 줌에서 고층 건물이 시야를 가림 → 카메라 높이 자동 보정 또는 가리는 건물 반투명 처리 (7단계)
- 높음 품질 폴리곤 예산 초과 (약 17만) → 외곽 건물 원거리 단순화·창문 메시 병합 (7단계)
- 웹 빌드 용량(4.8 기준 wasm 32MB, pck 5.5MB): 서버 brotli 압축, Pretendard 글꼴 서브셋 (10단계)
- 보행자·차량 (성능 확인 후)
- 건물 철거·재건축
- 사옥 시스템
- 날씨 효과
