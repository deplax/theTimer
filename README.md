# The Timer

macOS 메뉴바 타이머. 평소에는 메뉴바에 숫자 하나만 보인다.

- SwiftUI + AppKit 네이티브, macOS 26 이상 (Liquid Glass)
- Dock 아이콘 없음. 메뉴바에만 산다.

## 쓰는 법

메뉴바 숫자(쉬고 있을 땐 타이머 아이콘)를 클릭하고, 입력한 뒤 Enter.

| 입력 | 뜻 |
|---|---|
| `25` · `25m` · `25분` | 25분 |
| `1h 30m` · `1h30` · `1.5h` · `1시간 30분` | 1시간 30분 |
| `90s` · `30초` · `1:30:00` | 초 단위 / 시:분:초 |
| `15:30` · `3pm` · `3:30pm` · `오후 3시` · `3시 반` | 그 시각까지 (오전/오후 없이 `3:30`이면 더 가까운 쪽) |
| `+5` · `-1m` | 지금 타이머에 더하기/빼기 (끝난 타이머에 `+5`는 다시 알림) |
| `25/5` · `pomo` · `뽀모` | 집중 25분 / 휴식 5분 반복 |

한글 자판 상태로 친 `1ㅗ30ㅡ`(= `1h30m`)도 알아듣는다.

- **왼쪽 클릭**: 입력 팝오버 (최근 5개 + 즐겨찾기, ↑↓ 선택)
- **오른쪽 클릭**: 일시정지·시간 추가·정지·플로팅 창·설정·종료
- **스크롤**: 메뉴바 숫자 위에서 위로 올리면 +1분, 내리면 −1분 (설정에서 간격 변경)
- **알람 중 클릭**: 알람 확인

### 플로팅 창

설정이나 팝오버에서 켠다. 유리 위에 숫자 하나만 있는 창.

- 숫자를 치면 바로 입력 모드, Space = 일시정지, Enter = 새 타이머, ⌘W = 숨기기
- 마우스를 올리면 작은 일시정지·정지 버튼
- 오른쪽 클릭: 항상 위에, 크기(작게/중간/크게), 테마
- 배경을 끌어서 이동, 가장자리를 끌어서 크기 조절

### 설정 (⌘,)

- 테마: 맑은 유리 · 반투명 유리 · 다크 · 라이트 · 시스템 (손쉬운 사용 "투명도 줄이기"가 켜지면 자동으로 불투명)
- 강조색, 서체(SF Pro / Rounded / Mono), 굵기(울트라라이트~중간)
- 형식: `24:13` / `25′` / `1453`, 콜론 깜빡임, 메뉴바에 숫자 또는 진행률 링
- 끝난 뒤 초과 시간 표시(`+0:42`), 알림음, 끌 때까지 반복
- 반복 모드 기본값, 로그인 시 열기

### 자동화

- **단축어/Spotlight/Siri**: 타이머 시작, 일시정지·재개, 정지, 시간 추가, 남은 시간 확인
- **URL 스킴**
  - `thetimer://start?d=25m` (또는 `thetimer://start/25m`, 입력창과 같은 문법)
  - `thetimer://add?d=5m` · `thetimer://add?d=-5m`
  - `thetimer://pause` · `resume` · `toggle` · `stop` · `show`

## 개발

```sh
brew install xcodegen
xcodegen generate              # project.yml → TheTimer.xcodeproj
open TheTimer.xcodeproj

# 테스트 (타이머 로직·입력 해석·표시 형식)
cd Packages/TimerCore && swift test
# 또는
xcodebuild -project TheTimer.xcodeproj -scheme TheTimer test
```

구조:

```
Packages/TimerCore/   순수 로직 (시간을 밖에서 주입 → 테스트 가능)
  InputParser         입력 문법, 한글 자판 보정
  TimerMachine        상태 전이 (시작·일시정지·조정·반복·완료), 알림 경계, 다음 갱신 시각
  TimeFormatter       표시 형식 (올림, 1시간 이상은 h:mm:ss)
  RecentsList         최근·즐겨찾기
TheTimer/
  Timer/              TimerController(저장·갱신·App Nap 방지), 알림 예약, 알람 소리
  MenuBar/            메뉴바 항목, 입력 팝오버, 진행률 링
  Floating/           플로팅 창
  Settings/           설정 저장(UserDefaults)·설정 화면
  Theme/              테마(Liquid Glass)·숫자 표시
  Intents/            App Intents (단축어)
```

디버그 빌드에서 `THETIMER_SNAPSHOT=1 THETIMER_SNAPSHOT_OPEN=popoverwindow,settings`로 실행하면
열린 창을 샌드박스 컨테이너의 `tmp/snapshots`에 PNG로 저장하고 종료한다 (유리 효과는 찍히지 않음).
