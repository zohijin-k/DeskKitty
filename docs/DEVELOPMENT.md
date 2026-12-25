# 개발 가이드

이 문서는 Mac 버전을 다룹니다. Windows 버전의 코드는 `windows/`에 있으며 빌드 방법은 [Windows 안내](../windows/README.md#소스에서-빌드)를 참고하세요.

Apple Silicon Mac과 Swift 6.1 이상을 권장합니다. Swift 5 언어 모드와 macOS 14 배포 대상을 사용합니다. 별도 패키지나 API 키는 필요 없습니다.

## 실행과 검사

| 명령 | 결과 |
| --- | --- |
| make build | .build/DeskKitty.app 생성, 로컬 서명 및 검증 |
| make run | 새로 빌드한 앱 실행 |
| make test-core | GUI 없이 아이콘 복구, 모니터별 배치와 자동 밀림, 메모리 압력 표시, 포모도로 시간 계산, To do list 저장과 GitHub 응답 검증 |
| make test | 테스트 전용 앱에서 네트워크 없이 기능 검사 |
| make format | Sources와 Tests를 swift-format으로 정리 |
| make lint | 코드 스타일 검사 |
| make package | 배포용 .build/DeskKitty.zip 생성 |

`make test`는 로그인한 그래픽 세션에서 실행합니다. 편집 창과 테스트용 카드가 잠시 나타납니다. 레이아웃 검사는 기본 화면에서 1470 × 956포인트로 확인했습니다. 화면이 작거나 별도 디스플레이를 쓰면 위치 검사를 다시 확인해 주세요.

테스트 빌드는 별도 번들 ID와 임시 설정을 사용합니다. 폴더 테스트는 임시 폴더 안에서 이동을 모의하고, 터미널 테스트는 로컬에서 짧은 명령을 실행합니다. 네트워크 대신 샘플 HTML과 JSON을 사용합니다. 테스트에서 생성한 미리보기 파일은 .build 디렉터리에만 저장됩니다.

## README 이미지 만들기

`make test`는 가상 데이터와 앱의 그리기 함수를 사용해 `.build/`에 이미지를 생성합니다.

- `Tests/WidgetExamples.swift`에서 위젯 10개와 보조 Dock을 각각 `widgets/`에 저장하고 같은 순서로 `widget-gallery.jpg`에 모읍니다.
- 배치 예시는 `smart-layout.jpg`, `reminders.jpg`, `folders.jpg`로 저장합니다. `Tests/Preview.swift`는 시계와 모니터, 기여 그래프를 함께 그린 `preview.png`를 만듭니다.

이미지와 메타데이터를 확인하고 필요한 파일만 같은 하위 경로로 `docs/`에 복사합니다. 실제 화면 캡처, 계정, 경로, 디스플레이 식별자나 테스트 로그는 포함하지 않습니다.

## 코드 구조

| 작업 | 시작 파일 | 유의점 |
| --- | --- | --- |
| 시작과 메뉴 | main.swift, Menu.swift, QuickMenu.swift, Preferences.swift | 메뉴의 체크 상태는 설정에서 다시 읽습니다. 네트워크와 권한이 필요한 항목은 사용자가 선택한 뒤 활성화합니다. |
| 배치 | DisplayLayout.swift, ScreenProfiles.swift, SmartLayout.swift, LayoutEditor.swift, ClockPanel.swift | Piece의 숫자는 저장된 위치와 연결됩니다. 새 항목은 끝에 추가하세요. |
| 카드 | FlipClock.swift, Tiles.swift, Garden.swift, ActivityWidgets.swift, LoadStats.swift, CPU.swift | 그리기와 데이터 갱신을 분리합니다. GitHub 응답이 늦게 도착하면 계정 변경 여부를 확인합니다. |
| 미리 알림 | Reminders.swift, ReminderList.swift | EventKit 응답을 반영하기 전에 권한과 표시 설정을 확인합니다. |
| To do list | TodoList.swift, TodoWidget.swift, TodoComposer.swift, TodoWindow.swift, TodoGroupSheet.swift, DayPicker.swift | 할 일은 적은 날(`created`)에 속합니다. 날짜를 옮기면 이 값이 바뀝니다. 위젯은 글을 적는 동안에만 키보드 입력을 받습니다. 바뀔 때마다 파일에 저장합니다. 읽지 못한 파일은 이름을 바꿔 남겨 두고 덮어쓰지 않습니다. |
| 폴더 | IconJournal.swift, Shelf.swift, FolderBookmarks.swift, FolderActions.swift, FolderConfirmation.swift | 바로가기 해제와 실제 휴지통 이동은 별도 동작입니다. 확인 창이 닫힌 후에도 원본의 장치와 inode를 다시 확인합니다. |
| 터미널 | TerminalWidget.swift, TerminalWindows.swift, CommandJob.swift | 실행마다 새 zsh 프로세스를 만들고 작업 경로만 이어갑니다. 한글 조합 중 Return은 입력기가 먼저 처리합니다. |
| 포모도로 | FocusSession.swift, FocusWidget.swift, GlassWidget.swift | 남은 시간은 종료 시각에서 계산합니다. 화면 없이 검사할 수 있도록 시간 계산과 위젯을 분리합니다. |
| 보조 Dock | SideDock.swift | 왼쪽 가장자리에서 포인터가 잠시 머물 때만 표시합니다. |

## 출시 전 확인

1. 새 체크아웃에서 코드 스타일과 테스트를 확인하고 빌드합니다.
2. 일반 앱을 실행해 기본 상태에서 계정 연결이나 미리 알림 권한 요청이 없는지 확인합니다.
3. 실제 계정 연결과 해제, 도시 변경, 권한 거부, 다중 디스플레이 이동을 수동으로 점검합니다.
4. ZIP에 앱과 라이선스만 들어 있는지 확인합니다. 설정 파일, 테스트 출력, 개인 화면 캡처를 포함하지 마세요.
5. 공개 릴리스에는 지원하는 macOS 버전과 아키텍처, Developer ID 서명과 Apple 공증 여부를 표시합니다.

## 자동 검사와 별도 확인

GitHub Actions는 main 푸시와 PR에서 Swift 스타일, 핵심 테스트, GUI 테스트 컴파일, 앱 빌드와 ZIP 재설치 검사를 실행합니다. 테스트에 개인 키나 네트워크 계정이 필요하지 않습니다.

- `Tests/Core/main.swift`에서 파일을 숨긴 직후 정상 종료 처리를 생략해 재시작을 모의합니다. 같은 이름의 교체 폴더, 바로가기, 숨겨져 있던 폴더와 기록 파일 오류도 확인합니다.
- 화면 검사는 6개 작업 영역에서 모든 위젯의 크기와 경계를 계산합니다. 실제 디스플레이 연결은 별도 확인이 필요합니다. 외부 화면으로 위젯을 옮겨 저장하고, 연결 해제 후 화면 안에 표시되는지, 다시 연결하면 원래 위치로 돌아오는지 확인합니다.
- GitHub 응답은 테스트 데이터로 속성 순서, 따옴표, 개수 표기, 중복과 잘린 페이지를 확인합니다. 선택적으로 `.build/CoreChecks 파일경로`로 로컬에 저장한 공개 기여 HTML을 점검할 수 있습니다. 실제 응답 파일은 커밋하지 않습니다.
- `make test`는 합성한 한글 조합 상태와 반복 Return 키 입력을 검사합니다. 실물 키보드나 macOS 입력기 자체의 이상을 진단하는 검사는 아닙니다.

## 선택 사항인 Apple 공증

현재 일반 빌드는 로컬 서명입니다. [Apple 공증 안내](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)에 따라 배포용 인증서와 키체인 프로필을 준비한 관리자가 로컬에서만 실행합니다.

```sh
SIGN_IDENTITY="Developer ID Application: 이름 (팀 ID)" NOTARY_PROFILE="프로필명" bash Scripts/notarize.sh
```

스크립트는 새 디렉터리에 복사한 앱에 서명하고 Apple에 제출합니다. 공증과 티켓 검증, Gatekeeper 검사까지 성공한 경우에만 최종 ZIP과 SHA256SUMS를 생성합니다. 비밀번호나 인증서 파일을 저장소에 넣지 마세요.
