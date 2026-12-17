# CLAUDE.md — Godot 4 3D 게임 프로젝트

이 프로젝트는 대부분의 코드·씬 작업을 Claude Code가 하고, 사람(Jason)은 방향 결정·플레이 테스트·피드백을 맡는다.

## 게임 개요
- 장르: 3D 수중 생존 액션 — "무기를 가진 바다생물"이 되어 싸우고, 먹고, 커지며 살아남기
  (레퍼런스: Feed and Grow: Fish, Hungry Shark)
- 시점: 3인칭 ↔ 1인칭 전환 (기본 3인칭, `toggle_view` 키)
- 핵심 루프: 탐색 → 사냥/전투 → 사체 먹기 → 성장(크기·스탯↑) → 더 큰 먹잇감·더 위험한 구역 → 반복. 죽으면 처음부터.
- 플레이어블 생물: 황새치, 청새치, 톱상어, 일각고래, 쏠배감팽 (상세는 DESIGN.md)
- 아트 스타일: 로우폴리 (Blender MCP로 제작 가능한 수준 유지)
- 타깃 플랫폼: Windows 데스크톱 (추후 웹 export 검토)
- 기획 상세: **DESIGN.md** / 진행 순서: **ROADMAP.md** / 작업 프롬프트: **PROMPTS.md**

## 아키텍처 원칙 (생물 추가가 쉬워야 함)
- 모든 생물(플레이어·NPC 공통)은 `scenes/creatures/creature.tscn` 베이스를 상속/조합한다.
  - `CreatureData` (Resource, `.tres`): 이름, 기본 크기, 최대 체력, 속도, 대시 수치, 무기 종류, 먹이 등급
  - 컴포넌트 노드: `HealthComponent`, `GrowthComponent`, `Hurtbox`(Area3D), `WeaponBase` 상속 무기
  - 조종 주체만 다름: `PlayerController` 또는 `AIController`가 같은 생물 몸통을 움직인다.
- 새 생물 = `.tres` 하나 + 무기 스크립트 하나 + 모델. 기존 코드 수정 없이 추가되는 걸 목표로.
- 수중 이동: `CharacterBody3D` + 중력 없음 + 관성/물 저항 직접 계산. **roll(좌우 기울기)은 고정** (멀미 방지).

## 환경
- 엔진: Godot 4.7.x (Forward+), 언어: GDScript (C# 사용 안 함)
- Godot 실행 파일 (콘솔 버전, 출력이 터미널에 찍힘):
  `GODOT="C:/Tools/Godot/Godot_v4.7.1-stable_win64_console.exe"`
- MCP: `godot` (@coding-solo/godot-mcp) — 실행/디버그 출력/씬 생성·노드 추가에 사용
- MCP(선택): `blender` (blender-mcp) — 로우폴리 모델 제작 후 `assets/models/`에 .glb로 export

## 폴더 구조
```
scenes/      # .tscn — 기능 단위로 하위 폴더 (player/, enemies/, levels/, ui/)
scripts/     # 씬에 붙지 않는 공용 스크립트, autoload
assets/      # models/(.glb), textures/, audio/
addons/dev_tools/  # 개발용 도구 (DebugCapture). 게임 로직 넣지 말 것
tests/       # 테스트 씬 (test_*.tscn) — 기능 하나를 고립해서 확인
screenshots/ # 자동 캡처 결과 (git 무시)
```
- 씬과 그 씬 전용 스크립트는 같은 폴더에 둔다 (예: `scenes/player/player.tscn` + `player.gd`).
- `.godot/` 폴더는 절대 수정하지 않는다 (엔진 캐시).

## 코딩 규칙
- GDScript는 **정적 타입 필수**: `var speed: float = 5.0`, `func move(dir: Vector3) -> void:`
- 노드 참조는 `@onready var x: Node3D = $Path` 또는 `%UniqueName`. 경로 문자열 하드코딩 최소화.
- 조정 가능한 수치는 `@export`로 노출 (속도, 데미지, 쿨다운 등) — 사람이 인스펙터에서 튜닝할 수 있게.
- 노드 간 통신은 시그널 우선. 전역 상태는 autoload 하나(`GameState`)로 제한.
- 입력은 하드코딩 키 말고 Input Map 액션(`move_forward`, `jump` 등)으로. 새 액션은 project.godot `[input]`에 추가.
- 물리: 캐릭터는 `CharacterBody3D`, 굴러가는/부서지는 물체는 `RigidBody3D`. 콜리전 레이어는 아래 표대로.

| 레이어 | 용도 |
|---|---|
| 1 | world (해저 지형·바위·경계) |
| 2 | player 몸통 |
| 3 | npc 생물 몸통 |
| 4 | weapon hitbox (부리·톱·엄니 끝의 Area3D) |
| 5 | hurtbox (맞는 판정) |
| 6 | food (사체·고기 덩어리) |
| 7 | hazard (독가시 등 접촉 피해) |

- Input Map 액션: `swim_forward`, `swim_back`(S, 예약: 추후 다른 기능), `turn_left`, `turn_right`(A/D 좌우 선회), `ascend`, `descend`, `dash`, `attack`, `special`, `eat`, `toggle_view`, `pause`

## .tscn 직접 편집 시 주의
- 텍스트 편집은 가능하지만 `load_steps`, `ext_resource`/`sub_resource` id가 서로 맞아야 함.
- 노드 추가·씬 생성은 가능하면 godot MCP 도구를 우선 사용, 직접 편집했으면 반드시 아래 검증 루프 실행.
- UID(`uid://...`)가 꼬이면 MCP의 UID 업데이트 도구로 재저장.

## 검증 루프 (변경할 때마다 필수)
1. **파싱/에러 체크** (창 없이):
   `"$GODOT" --headless --path . --quit 2>&1 | tail -n 40`
   → `SCRIPT ERROR`, `Parse Error`, `Failed to load` 가 하나라도 있으면 고치고 다시.
2. **눈으로 확인** (실제 렌더링):
   `"$GODOT" --path . -- --screenshot=screenshots/latest.png --frames=90`
   특정 씬만: `"$GODOT" --path . res://tests/test_xxx.tscn -- --screenshot=screenshots/test_xxx.png`
   → 저장된 PNG를 Read로 열어서 의도대로 보이는지 직접 확인하고, 본 것을 보고에 한 줄로 적는다.
3. 동작(이동·충돌 등)은 스크린샷만으로 부족하면 `print()` 로그를 찍고 MCP의 debug output으로 확인.
4. "완료"라고 말하기 전에 1~2번을 통과해야 한다. 손맛·재미 판단은 사람에게 맡기고, 확인해 달라고 요청한다.

## 작업 방식
- 큰 기능은 먼저 계획(파일 목록 + 노드 구조)을 짧게 제시하고 시작.
- 기능 하나 = 커밋 하나. 커밋 메시지는 한국어 OK, `feat: 플레이어 점프 추가` 형식.
- ROADMAP.md의 현재 단계 체크리스트를 작업 후 갱신.
- 확실하지 않은 Godot API는 추측하지 말고 문서(Context7 또는 docs.godotengine.org) 확인. Godot 3 문법(`KinematicBody`, `yield`, `export var`) 쓰지 말 것.
