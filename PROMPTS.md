# PROMPTS — Claude Code에 순서대로 넣을 작업 지시

사용법: 한 세션에 프롬프트 하나. 끝나면 직접 F5로 플레이 → 피드백 → 커밋 → `/clear` → 다음.
모든 프롬프트 앞에 공통으로 붙일 필요 없음 — CLAUDE.md에 규칙이 다 있음.

---

### P0. 세팅 확인
```
CLAUDE.md, DESIGN.md, ROADMAP.md 읽어. 그다음 검증 루프 1~2번 돌려서 스크린샷 확인하고,
CLAUDE.md의 Input Map 액션 목록을 project.godot [input]에 추가해줘.
키 배치: WASD, Space 상승, Ctrl 하강, Shift 대시, 좌클릭 attack, 우클릭 special, E eat, V toggle_view, Esc pause.
```

### P1. 생물 베이스 구조
```
CLAUDE.md "아키텍처 원칙" 대로 생물 베이스를 만들어줘.
- CreatureData 리소스(class_name), HealthComponent, GrowthComponent, Hurtbox, WeaponBase(추상)
- scenes/creatures/creature.tscn: CharacterBody3D 몸통(캡슐 + 앞에 원뿔 부리 메시)
- 아직 움직임/AI 없음. 구조와 시그널(died, damaged, leveled_up)만.
- data/creatures/swordfish.tres 하나 만들기.
코드 쓰기 전에 노드 트리와 파일 목록을 먼저 보여줘.
```

### P2. 수중 이동
```
PlayerController를 만들어서 creature에 붙여줘. DESIGN.md 4장 기준.
- 마우스로 pitch/yaw (pitch는 ±80도 제한), roll 고정, 마우스 캡처
- WASD + Space/Ctrl 6자유도, 가속/최고속도/물 저항은 전부 CreatureData의 @export 값
- Shift 대시: 스태미나 소모, 쿨다운
- 몸통은 진행 방향으로 부드럽게 회전 (slerp)
tests/test_swim.tscn 만들어서 빈 공간 + 바닥 + 기준 박스 몇 개 두고 확인.
```
→ **직접 헤엄쳐보고** 속도/저항 수치 피드백 주기. 여기 손맛이 게임 전체를 좌우함.

### P3. 카메라
```
3인칭/1인칭 전환 카메라 만들어줘 (toggle_view).
- 3인칭: SpringArm3D, 지형에 닿으면 당겨짐, 몸 크기(scale)에 비례해 거리 증가
- 1인칭: 눈 위치, 부리 끝이 화면 아래 중앙에 보이게, 자기 몸 메시는 숨기되 부리는 보이게
- 전환 시 0.25초 보간
두 시점 각각 스크린샷 찍어서 확인해줘.
```

### P4. 산호초 맵 + 분위기
```
scenes/levels/reef.tscn 그레이박스 맵 만들어줘.
- 200x200 정도 해저 바닥(약간 굴곡), 바위·산호 대신 박스/구 덩어리, 투명한 수면 평면
- 맵 경계 (보이지 않는 벽 or 멀리 가면 밀어내기)
- 수중 분위기: 청록 포그, 깊이에 따라 어두워짐, 떠다니는 입자(GPUParticles3D)
main.tscn을 이 맵 + 플레이어로 교체. 스크린샷으로 분위기 확인.
```

### P5. 먹이 물고기 떼
```
NPC용 AIController와 작은 먹이 물고기를 만들어줘.
- 떼 행동(boids: 분리/정렬/응집) + 플레이어가 가까우면 흩어져 도망
- 성능 위해 개체 수 많으면 MultiMesh 고려, 우선 30마리로 시작
- 먹이도 creature 베이스 사용 (CreatureData: sardine.tres)
```

### P6. 황새치 무기
```
WeaponBase를 상속한 SwordfishBill 만들어줘. DESIGN.md 3·5장 기준.
- attack: 좌우 베기 (부리 끝 Area3D 히트박스가 짧게 휘둘러짐), 출혈 도트
- special: 돌진 베기 (짧은 대시 + 경로상 히트)
- 피해 = 공격력 × 속도 보너스
- 히트스톱 0.05초, 카메라 흔들림, 피 구름 파티클
- 같은 공격에 같은 대상 1회만 판정
```

### P7. 먹기 & 성장
```
- 죽은 생물은 가라앉는 사체(food 레이어)가 됨. E 누르고 있으면 뜯어먹기 → XP
- 나보다 너무 큰 사체는 여러 번 뜯어야 함
- 레벨업: scale·체력·공격력 증가, 선회력 감소, 카메라 거리 갱신
- 레벨 1~5 수치는 CreatureData에 곡선(Curve)으로
```

### P8. 포식자 상어
```
포식자 NPC 상어 만들어줘 (무기 없음, 물기 공격).
- 상태머신: 순찰 → 플레이어 감지(나보다 작으면) → 추격 → 공격 → 놓치면 복귀
- 플레이어가 충분히 커지면(레벨 4+) 상어가 오히려 피하게
```

### P9. HUD + 사망/재시작
```
- HUD: 체력, 스태미나, 성장 바(레벨), 1인칭일 때 조준점
- 사망 시: 슬로모 → "먹혔다" 화면 → R로 재시작
- 일시정지 메뉴 (재개, 재시작, 종료)
```
→ 여기까지가 v0.1. **직접 15분 플레이하고 재미 판단.**

### P10. 새 생물 추가 (반복용 템플릿)
```
DESIGN.md 3장의 [생물이름]을 추가해줘.
- data/creatures/[name].tres + WeaponBase 상속 무기 스크립트
- 기존 코드 수정이 필요하면 먼저 이유를 말하고 허락받아
- tests/test_[name].tscn에서 샌드백 NPC 상대로 공격·특수 확인
```
