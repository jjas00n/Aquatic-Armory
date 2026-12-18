# ROADMAP — 진행 방식

원칙: **"플레이 가능한 상태"를 절대 깨지 않는다.** 매 단계가 끝나면 F5로 실행해서 뭔가 할 수 있어야 함.
역할 분담: Claude = 구현·검증 / Jason = 방향 결정, 직접 플레이, "재미있나?" 판단.
컨셉: **무기 바다생물 vs 인간 보스 — 소울라이크 보스러시** (상세는 DESIGN.md, 작업 프롬프트는 PROMPTS.md)

---

## 0단계 — 기획 (사람)
- [x] CLAUDE.md "게임 개요" 채우기
- [x] 컨셉 전환: 생존·성장 → 소울라이크 보스러시 (DESIGN.md 재작성)
- [x] 1차 완성 범위 정하기 → DESIGN.md 8장 (황새치 1종 vs 작살 어부 1페이즈)
> 팁: 범위를 작게. 보스 하나를 "제대로" 만드는 게 보스 셋을 대충 만드는 것보다 낫다.

## 1단계 — 세팅 & 검증 루프 (Claude)
- [x] SETUP.md 끝내고 MCP 연결 확인
- [x] 헤드리스 체크 + 스크린샷 루프가 도는지 확인
- [x] Input Map 기본 액션 추가 — `tests/test_input.gd`로 검증
- [x] **M** Input Map 교체: eat·toggle_view 삭제, dodge(Space)·aim·guard·heal·lock_on 추가, special → Q (PROMPTS.md M)
  - ascend/descend는 P2-fix에서 이동 코드와 함께 제거 완료

## 2단계 — 회색 상자 프로토타입: 황새치 vs 작살 어부 1페이즈 (가장 중요)
아트 없이 캡슐·박스로만. 프롬프트는 PROMPTS.md.
- [x] P1 생물 베이스 구조 (CreatureData, 컴포넌트) — `tests/test_creature.gd` 헤드리스 테스트
- [x] P2 수중 이동 + 관성 + 대시 — SwimMotor(플레이어·AI 공용) + PlayerController (A/D 선회, Shift 홀드 대시), `tests/test_swim_motor.gd`, `tests/test_player_input.gd`
- [x] **M** 컨셉 전환 정리: CLAUDE.md 갱신, GrowthComponent 삭제
- [x] **P2-fix** Space 회피(무적 프레임) + 공용 스태미나 + 입력 버퍼, 상승/하강 키 제거 — StaminaComponent, InputBuffer, `tests/test_dodge.tscn`(F6), `tests/test_dodge_logic.gd`
- [x] P3 카메라: 3인칭 기본 + aim 1인칭 조준 + 록온 — CameraRig, LockOn, LockOnPoint, `tests/test_camera.tscn`(F6), `tests/test_lock_on.gd`
- [x] P4 보스 아레나 그레이박스 (shallow_bay, 지름 60m 원형) — Arena 공용 스크립트, main.tscn 교체, `tests/test_arena.gd`
- [x] **중간 체크: 헤엄치기·회피가 기분 좋은가?** — OK. 좌우 선회가 경직된 느낌 → 4단계 아트 패스에서 머리·몸통 연결 회전으로 해결 예정
- [x] P5 Boss 베이스 + BossAttack 리소스 + 샌드백 보스 — 상태머신·페이즈·경직/그로기, Hitbox, 데미지 숫자, `tests/test_boss_dummy.tscn`(F6), `tests/test_boss.gd`
- [x] P6 황새치 무기: 베기 3연타 + 돌진 베기 + 경직 누적 + 피격 연출 + **칼춤 후퇴**(DESIGN 4-1: 베기 → S 회전 후퇴 → 공격 역류 찌르기)
  — WeaponMove 리소스 + WeaponBase 동작 실행기(애니메이션 트랙 자동 생성), SwordfishBill, 히트스톱·카메라 흔들림·FOV 킥·파티클, S 후진 수영,
	`tests/test_swordfish_bill.gd`, `tests/test_boss_dummy.tscn`(F6)
  - 미정: 소용돌이 베기(4-1 3단, v0.1 제외), 찌르기 중 슈퍼아머(P7 플레이어 경직 생기면 결정), 출혈 누적(시스템 없음)
- [x] P7 회복(heal 3회) + 플레이어 피격·사망 + 아레나 즉시 재시작
  — HealComponent(R, 1초 시전·이동 50%·맞으면 끊김·횟수 선소모), 피격 = 히트스톱 + 경직 0.3초 + 넉백(SwimMotor.stun),
	WeaponMove.super_armor, BossFight(슬로모 → ResultScreen → R/자동 2초 재시작, 리로드 없이 Boss.reset_fight·Creature.revive),
	main.tscn에 샌드백 보스 + BossFight (P8에서 작살 어부로 교체), `tests/test_heal_hit_death.gd`
- [x] P8 작살 어부 1페이즈 (DESIGN 7장 B1 개정판: 잠수부 — 작살 3연찌르기 / 작살 던지기 → 작살 뽑기, 산소통 약점)
  — Boss 확장: BossAttack.active_windows(다단·타별 배율)·follow_up·selectable, BossAttackRig 훅, Hurtbox.stagger_multiplier,
	HarpoonRig(줄 달린 투사체·바위=cover에 꽂힘), ThrustRig, main.tscn 보스 교체, `tests/test_harpoon_diver.gd`
  - 바위에 꽂힘 [결정 필요] → `HarpoonRig.stuck_bonus_enabled`(기본 켬): 뽑기 실패 + 후딜 +2초. "헤엄쳐 가서 뽑기"는 미구현
  - 2페이즈(씨 스쿠터)·3페이즈(구형 그물)는 v0.1 범위 밖 — 지금은 체력 전체가 1페이즈
- [x] P9 HUD + 보스 체력바 + 보스전 흐름 (등장·승리·일시정지)
  — GaugeBar(피해 잔상), HUD(체력·스태미나·회복 칸 / 보스 이름·체력바·경직 게이지 / 조준점 / 등장 이름 2초),
	PauseMenu(Esc: 계속·다시 시작·종료), 승리 화면에 보스 이름·클리어 시간, `tests/test_hud_flow.gd` → **v0.1 완성**
- [ ] **Jason 플레이 테스트 10판+ → "억울하게 죽은 순간" 메모 → 수정** (아트 넣기 전에!)
  - [x] 1차 피드백: Shift 대시가 너무 좋음 → 비활성화 (`PlayerController.dash_enabled = false`, 코드는 유지)
  - [x] 1차 피드백: 보스 옆구리가 너무 안전 → 작살 휘두르기 추가 (BossAttack 각도 조건 `min/max_angle_deg`, 3연찌르기는 정면 60° 이내로)
  - [ ] **메모: Space 회피할 때 이동 방향으로 몸 회전** (대시 대신 회피가 주 이동기가 되니 방향감 보강)

## 2.5단계 — 콘텐츠 확장 (구조 검증)
- [ ] 작살 어부 2페이즈 (잠수복, 근접 작살, 약점 산소통)
- [ ] 보스 B2 잠수함 (부위 파괴) — PROMPTS.md P10
- [ ] 생물 추가: 청새치 → 톱상어 → 일각고래(가드·숨 게이지) → 쏠배감팽(독) — PROMPTS.md P11
- [ ] 보스·생물 추가할 때 베이스 코드 수정이 많이 필요하면 → 구조 리팩터링 먼저

## 3단계 — 게임 구조
- [ ] GameState autoload (처치한 보스, 해금 생물, 영구 강화, 설정)
- [ ] 은신처(허브): 생물 선택, 보스 선택
- [ ] 보스 처치 보상 (생물 해금 / 무기 강화 / 회복 횟수 +1)
- [ ] 타이틀 화면, 저장/불러오기 (`user://` + JSON 또는 Resource)
- [ ] 사운드 자리 마련 (보스 예고음 우선 — 패턴 읽기에 중요)

## 4단계 — 아트 패스
- [ ] 스타일 고정: 로우폴리 + 단색 팔레트 (일관성 > 디테일)
- [ ] Blender MCP로 생물·보스 모델 제작 → .glb export → 캡슐 교체
   또는 무료 에셋 (Kenney, Quaternius, Poly Haven) 사용
- [ ] **생물 머리·몸통(·꼬리) 분리 구성 + 연결 회전** — 좌우 선회 시 머리가 먼저 돌고 몸통·꼬리가 늦게 따라오며 휘어지게
   (P4 중간 체크 피드백: 지금 A/D 선회가 한 덩어리로 돌아 경직돼 보임. 선회 입력 로직은 그대로 두고 모델 쪽 본/피벗 지연으로 해결)
- [ ] 보스 애니메이션 (예고 모션이 잘 읽히는 게 최우선)
- [ ] 조명·환경, 파티클, 화면 흔들림 등 "손맛" 연출

## 5단계 — 다듬기 & 빌드
- [ ] 성능 확인 (60fps), 버그 정리
- [ ] Export 템플릿 설치 → Windows 빌드
- [ ] itch.io 업로드 (선택)

---

## 매 세션 루틴 (Claude Code)
1. 시작: "ROADMAP.md 현재 단계 보고, 다음 할 일 하나 제안해줘"
2. 진행: 기능 1개 구현 → 검증 루프 → 스크린샷 보고
3. Jason: F5로 직접 플레이 → 피드백 ("회피 거리 짧아", "작살 예고가 안 보여")
4. 마무리: 커밋 + ROADMAP 체크

## 막혔을 때
- 같은 에러로 3번 넘게 왔다갔다하면 → 멈추고 원인 가설부터 정리하게 하기
- 회피·카메라·보스 타이밍 같은 "느낌" 문제 → 수치를 @export로 빼게 해서 직접 인스펙터에서 조정
- 컨텍스트가 길어지면 → `/clear` 후 "CLAUDE.md, ROADMAP.md 읽고 이어서"
