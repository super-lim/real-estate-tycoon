# CHANGELOG

형식: [Keep a Changelog](https://keepachangelog.com/ko/1.1.0/) · 버전: SemVer (`0.x` = 개발 중)

## [Unreleased]

### Changed — 엔진 업그레이드 (2026-12-16)
- Godot 4.5.1 → **4.8 stable** (최신 안정판 확인 누락을 사용자가 지적). 단위 18개·입력 통합 19개 테스트, 스모크 테스트, 렌더링·웹 빌드 재검증 통과


### Added — 2단계: 3D 도시 프로토타입 (2026-12-16)
- 구도심 1구역(16×11 타일) + 10필지 데이터 (`districts.json`, `lots.json`), MVP 건물 5종·경제 v0.1 수치 (`buildings.json`, `economy.json`)
- 데이터 로더·검증 (`GameData`, `CityLayout`), 숫자 표기 유틸 (`Format`)
- 3D 도시: 지면·보도·도로 표시·공원, 기존 건물(장식), 외곽 확장 도시, 가로수·가로등(MultiMesh)
- 건물 비주얼 빌더: 5종 × 레벨 1~10 (층수, Lv4 외벽, Lv5 옥상 설비, Lv7 캐노피·조명, Lv8 셋백, Lv10 시그니처 루프)
- 공용 셰이더 1개 (정점 색 + 야간 창문 발광), 낮/저녁/밤 전환
- 카메라: 이동·회전·줌(커서 방향)·경계, 마우스·키보드·터치·핀치·트랙패드
- 필지 선택/호버 하이라이트, 개발용 오버레이(성능 지표, 품질·시간대 전환, 필지 정보, 건물 미리보기 키)
- 그래픽 품질 프리셋 낮음/중간/높음 (`data/config/graphics.json`)
- 테스트: 단위 테스트 러너, 입력 통합 테스트, 스모크 테스트, 스크린샷 스크립트, 웹 내보내기 스크립트
- 글꼴: Pretendard (SIL OFL 1.1)

### Changed
- `rent_time_scale = 60` 사용자 확정
- MVP 건물 최대 층수 하향 (오피스 L10 48층 → 32층): 초고층·랜드마크(6단계)가 더 높아질 여지 확보


### Added
- 2026-12-16 · 1단계: 프로젝트 골격 생성 (Godot 4.5.1, GL Compatibility 렌더러, 폴더 구조, .gitignore/.gitattributes/.editorconfig)
- 2026-12-16 · 설계 문서: GAME_DESIGN_DOCUMENT, ECONOMY_BALANCE(v0.1), MONETIZATION_PLAN, DEVELOPMENT_ROADMAP, TECHNICAL_ARCHITECTURE, TASK_TRACKER, docs/UI_UX_DESIGN_SYSTEM
