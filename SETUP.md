# 세팅 가이드 (Windows 기준, 1회만)

## 1. 설치
1. **Godot 4.7.x (Standard, 비-.NET 버전)** — https://godotengine.org/download
   - zip 풀어서 `C:/Tools/Godot/`에 둔다. 안에 `..._win64.exe`와 `..._win64_console.exe` 두 개가 있음.
   - Claude Code 명령에는 **console 버전**을 쓴다 (로그가 터미널에 찍힘).
2. **Node.js 18+** — godot-mcp 실행용 (`node -v`로 확인)
3. **Git** + GitHub 저장소 하나 (예: `jjas00n/<게임이름>`)
4. (선택) **Blender 4.x** + **uv** — 에셋을 Claude가 만들게 할 경우

## 2. 프로젝트 만들기
1. 이 스타터 킷 압축을 원하는 폴더에 푼다 (예: `D:/dev/mygame`).
2. Godot 실행 → Project Manager → **Import** → 그 폴더의 `project.godot` 선택 → 열기.
   - 처음 열 때 Godot이 `.godot/` 캐시를 만들고 project.godot을 정리함. 정상.
   - F5로 실행해서 바닥 + 박스가 보이면 OK.
3. `project.godot`에서 `config/name`을 게임 이름으로 바꾼다.
4. `git init` → 첫 커밋 → GitHub에 push.

## 3. 경로 맞추기
- `.mcp.json`의 `GODOT_PATH`와 `CLAUDE.md`의 `GODOT=` 경로를 실제 console exe 경로로 수정.
- Mac/Linux라면 `.mcp.json`을 이렇게:
  ```json
  { "mcpServers": { "godot": { "command": "npx", "args": ["-y", "@coding-solo/godot-mcp"],
    "env": { "GODOT_PATH": "/Applications/Godot.app/Contents/MacOS/Godot" } } } }
  ```

## 4. Claude Code 연결
프로젝트 폴더에서:
```bash
claude            # 처음 실행 시 .mcp.json의 godot 서버 사용 승인
/mcp              # godot 서버가 connected인지 확인
```
- (선택) Blender MCP: Blender에 addon.py 설치 → N 패널 BlenderMCP 탭 → Connect 후
  `claude mcp add blender uvx blender-mcp`

## 5. 동작 확인 (Claude Code에 그대로 시켜보기)
> "CLAUDE.md 읽고, 검증 루프 1~2번 돌려서 스크린샷 확인해줘"

- 헤드리스 체크에 에러 없음 + `screenshots/latest.png`에 박스가 보이면 세팅 완료.
- 스크린샷이 검게 나오면: `--frames=` 값을 늘리거나(셰이더 컴파일 대기), GPU 드라이버 확인.
