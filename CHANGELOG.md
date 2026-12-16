# CHANGELOG

형식: [Keep a Changelog](https://keepachangelog.com/ko/1.1.0/) · 버전: SemVer (`0.x` = 개발 중)

## [Unreleased]

### Added — 3단계: 매입 → 건설 → 완공, 저장/불러오기 (2026-12-16)
- 필지 매입, 건물 선택·건설 시작, 시간 경과 완공 (타임스탬프 기반, 게임을 꺼도 공사 진행)
- 커맨드 구조: `CommandProcessor`(검증→적용), `LocalBackend` — 8단계에서 서버로 교체할 자리
- 회사 등급 6단계 (`economy.json` `company_grades`, 총자산 기준), 건물 해금 조건 표시
- 저장/불러오기: `user://save/slot_0.json` + 직전 정상본 `.bak` 자동 복구, 저장 형식 version 1
- 시간 역행 감지 (`TrustedClock`): 기기 시계를 되돌려도 공사·수익 시간이 거꾸로 가지 않음
- UI: 필지 패널(매입/건물 카드/공사 진행률/운영 중), 상단 바(회사 등급·현금·총자산·건설 슬롯), 알림 토스트, 오프라인 요약
- 3D: 비계·크레인 공사 연출, 건물이 진행률만큼 올라감, 완공 팝 애니메이션·파티클, 보유 깃발
- 개발용: "새 게임" 버튼(확인창), `--newgame --cash --do=` 명령줄 옵션
- 테스트: 상태·저장·시계·커맨드·수식 단위 테스트, 게임플레이 통합 테스트(25 체크)

### Changed
- 개발용 건물 미리보기 키(2단계) 제거 → 실제 게임 상태로 건물 표시
- 상단 바·알림을 화면 가운데 정렬

### Fixed
- 웹 빌드에서 새로고침하면 저장이 사라지던 문제 (이름 변경 방식 저장은 IndexedDB에 반영되지 않음 → 파일 직접 기록 + `.bak`)
- 시간 역행 알림이 매 프레임 반복되던 문제, "새 게임" 후 개발용 시간 이동이 남던 문제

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
