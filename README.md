# REAL ESTATE TYCOON : CITY EMPIRE

3D 부동산 개발 경영 타이쿤 · Godot 4.5 · GDScript · PC 웹 / 모바일 웹 / Android / iOS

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

1. **Godot 4.5.1 설치**: https://godotengine.org/download 에서 *Standard* 버전(.NET 아님)을 받는다.
   설치 프로그램 없이 압축만 풀면 실행된다.
2. **프로젝트 받기**: GitHub 저장소를 연결한 뒤 `git clone <저장소 주소>` 또는 GitHub에서 *Code → Download ZIP*.
3. Godot 실행 → **Import** → 이 폴더의 `project.godot` 선택 → *Import & Edit*.
4. 오른쪽 위 ▶ (F5)로 실행한다. (2단계부터 실행할 장면이 생긴다.)

## 테스트 (2단계에서 추가 예정)
```bash
godot --headless --path . -s tests/run_tests.gd
```

## 폴더 구조
`src/core` 순수 게임 규칙 · `src/world` 3D · `src/ui` 화면 · `data/balance` 밸런스 수치(JSON) · `tests` 자동 테스트 · `server/supabase` 백엔드
자세한 내용은 TECHNICAL_ARCHITECTURE.md 참고.
