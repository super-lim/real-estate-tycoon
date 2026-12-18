# REAL ESTATE TYCOON : CITY EMPIRE

3D 부동산 개발 경영 타이쿤 · Godot 4.8 · GDScript · PC 웹 / 모바일 웹 / Android / iOS

## 문서
| 문서 | 내용 |
|------|------|
| [GAME_DESIGN_DOCUMENT.md](GAME_DESIGN_DOCUMENT.md) | 게임 디자인 |
| [ECONOMY_BALANCE.md](ECONOMY_BALANCE.md) | 경제·밸런스 공식과 수치 |
| [MONETIZATION_PLAN.md](MONETIZATION_PLAN.md) | 수익화 |
| [TECHNICAL_ARCHITECTURE.md](TECHNICAL_ARCHITECTURE.md) | 기술 구조 |
| [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md) | 로드맵 |
| [TASK_TRACKER.md](TASK_TRACKER.md) | 작업 현황 |
| [CHANGELOG.md](CHANGELOG.md) | 변경 기록 |
| [docs/UI_UX_DESIGN_SYSTEM.md](docs/UI_UX_DESIGN_SYSTEM.md) | UI/UX 디자인 시스템 |

## 내 PC에서 실행하기 (초보자용)

1. **Godot 4.8 설치**: https://godotengine.org/download 에서 *Standard* 버전(.NET 아님)을 받는다.
   설치 프로그램 없이 압축만 풀면 실행된다.
2. **프로젝트 받기**: GitHub 저장소를 연결한 뒤 `git clone <저장소 주소>` 또는 GitHub에서 *Code → Download ZIP*.
3. Godot 실행 → **Import** → 이 폴더의 `project.godot` 선택 → *Import & Edit*.
4. 오른쪽 위 ▶ (F5)로 실행한다. 구도심 3D 도시가 나타난다.
5. 필지를 클릭 → **매입하기** → 건물 카드에서 **건설 시작**. 공사 시간이 지나면 완공된다 (게임을 꺼도 진행).
   완공되면 임대료가 쌓인다 → 패널의 **임대료 받기** 또는 화면 아래 **임대료 모두 받기** → **업그레이드**.
   왼쪽 아래 **퀘스트 카드**가 다음 할 일을 알려 준다. **미션 · 출석**에서 일일 보상, **내 회사**에서 등급 혜택과 보유 필지를 본다.
   회사 등급 2부터 필지 패널에서 **매각**·**재건축**이 열린다.
   진행 상황은 자동 저장된다. 처음부터 하려면 F3 오버레이의 **새 게임 (개발용)**.
6. 건물 단계 비교: `src/world/showcase/BuildingShowcase.tscn`을 열고 **F6**(현재 씬 실행).

### 조작법
| 동작 | PC | 터치 |
|------|----|------|
| 이동 | 왼쪽 드래그 / WASD·방향키 | 한 손가락 드래그 |
| 회전 | 오른쪽(가운데) 드래그 / Q·E | 두 손가락 비틀기 |
| 줌 | 휠 / +·− | 핀치 |
| 필지 선택 / 해제 | 클릭 / Esc 또는 빈 곳 클릭 | 탭 |
| 시간대 · 그래픽 품질 · 오버레이 | T · G · F3 | 왼쪽 위 버튼 |

## 테스트
```bash
tools/run_tests.sh      # 단위 + 통합 테스트 (입력, 게임플레이, 진행)
tools/smoke_test.sh     # 메인 씬 헤드리스 실행 점검
```
Windows에서는 Git Bash로 실행하거나, `godot --headless --path . -s tests/run_tests.gd`를 직접 실행한다.

## 경제 시뮬레이터
```bash
godot --headless --path . -s tools/sim_economy.gd                                # 7일, 접속 패턴 3종
godot --headless --path . -s tools/sim_economy.gd -- --set=rent_time_scale=30    # 수치를 바꿔 비교 (파일은 그대로)
```
결과: 콘솔 요약 + `build/sim/economy_<패턴>.csv` (엑셀로 열어 자산 곡선 확인)

## 웹 빌드
1. Godot 에디터 → 편집기 → **내보내기 템플릿 관리** → 다운로드 및 설치 (최초 1회)
2. `tools/export_web.sh` 또는 에디터 → 프로젝트 → 내보내기 → Web
3. `cd build/web && python3 -m http.server 8060` → 브라우저에서 http://localhost:8060

## 스크린샷 (5단계)
| 튜토리얼 퀘스트 | 사업성 분석·매각·재건축 | 일일 미션·출석 | 내 회사 |
|----|----|----|----|
| ![tutorial](docs/screenshots/phase5_tutorial.png) | ![lot](docs/screenshots/phase5_lot.png) | ![missions](docs/screenshots/phase5_missions.png) | ![company](docs/screenshots/phase5_company.png) |

## 스크린샷 (4단계)
| 운영 중 (임대료·업그레이드) | 업그레이드 중 | 부재 중 결과 |
|----|----|----|
| ![operating](docs/screenshots/phase4_operating.png) | ![upgrading](docs/screenshots/phase4_upgrading.png) | ![offline](docs/screenshots/phase4_offline.png) |

## 스크린샷 (3단계)
| 공사 중 (비계·크레인, 진행률) | 완공 후 운영 중 |
|----|----|
| ![construction](docs/screenshots/phase3_construction.png) | ![completed](docs/screenshots/phase3_completed.png) |

## 스크린샷 (2단계)
| 낮 | 밤 | 건물 레벨 비교 |
|----|----|---------------|
| ![day](docs/screenshots/phase2_day.png) | ![night](docs/screenshots/phase2_night.png) | ![showcase](docs/screenshots/phase2_showcase.png) |

## 폴더 구조
`src/core` 순수 게임 규칙 · `src/world` 3D · `src/ui` 화면 · `data/balance` 밸런스 수치(JSON) · `tests` 자동 테스트 · `server/supabase` 백엔드
자세한 내용은 TECHNICAL_ARCHITECTURE.md 참고.
