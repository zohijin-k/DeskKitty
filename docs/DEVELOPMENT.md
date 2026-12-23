# 개발 가이드

Apple Silicon Mac과 Swift 6.1 이상을 권장합니다. Swift 5 언어 모드와 macOS 14 배포 대상을 사용합니다. 별도 패키지나 API 키는 필요 없습니다.

## 실행과 검사

| 명령 | 결과 |
| --- | --- |
| make build | .build/DeskKitty.app 생성, 로컬 서명 및 검증 |
| make run | 새로 빌드한 앱 실행 |
| make test | 테스트 전용 앱에서 네트워크 없이 기능 검사 |
| make format | Sources와 Tests를 swift-format으로 정리 |
| make lint | 코드 스타일 검사 |
| make package | 배포용 .build/DeskKitty.zip 생성 |

테스트는 로그인한 그래픽 세션에서 실행합니다. 편집 창과 테스트용 카드가 잠시 나타납니다. 레이아웃 검사는 기본 화면에서 1470 × 956포인트로 확인했습니다. 화면이 작거나 별도 디스플레이를 쓰면 위치 검사를 다시 확인해 주세요.

테스트 빌드는 별도 번들 ID와 임시 설정을 사용합니다. 폴더 테스트는 임시 폴더 안에서 이동을 모의하고, 터미널 테스트는 로컬에서 짧은 명령을 실행합니다. 네트워크 대신 샘플 HTML과 JSON을 사용합니다. 테스트에서 생성한 미리보기 파일은 .build 디렉터리에만 저장됩니다.

## 코드 구조

| 작업 | 시작 파일 | 유의점 |
| --- | --- | --- |
| 시작과 메뉴 | main.swift, Menu.swift, Preferences.swift | 메뉴의 체크 상태는 설정에서 다시 읽습니다. 네트워크와 권한이 필요한 항목은 사용자가 선택한 뒤 활성화합니다. |
| 배치 | LayoutEditor.swift, ClockPanel.swift | Piece의 숫자는 저장된 위치와 연결됩니다. 새 항목은 끝에 추가하세요. |
| 카드 | FlipClock.swift, Tiles.swift, ActivityWidgets.swift, CPU.swift | 그리기와 데이터 갱신을 분리합니다. GitHub 응답이 늦게 도착하면 계정 변경 여부를 확인합니다. |
| 미리 알림 | Reminders.swift | EventKit 응답을 반영하기 전에 권한과 표시 설정을 확인합니다. |
| 폴더 | Shelf.swift, FolderBookmarks.swift, FolderActions.swift, FolderConfirmation.swift | 바로가기 해제와 실제 휴지통 이동은 별도 동작입니다. 확인 창이 닫힌 후에도 원본의 장치와 inode를 다시 확인합니다. |
| 터미널 | TerminalWidget.swift, CommandJob.swift | 실행마다 새 zsh 프로세스를 만들고 작업 경로만 이어갑니다. 한글 조합 중 Return은 입력기가 먼저 처리합니다. |
| 보조 Dock | SideDock.swift | 왼쪽 가장자리에서 포인터가 잠시 머물 때만 표시합니다. |

## 출시 전 확인

1. 새 체크아웃에서 코드 스타일과 테스트를 확인하고 빌드합니다.
2. 일반 앱을 실행해 기본 상태에서 계정 연결이나 미리 알림 권한 요청이 없는지 확인합니다.
3. 실제 계정 연결과 해제, 도시 변경, 권한 거부, 다중 디스플레이 이동을 수동으로 점검합니다.
4. ZIP에 앱과 라이선스만 들어 있는지 확인합니다. 설정 파일, 테스트 출력, 개인 화면 캡처를 포함하지 마세요.
5. 공개 릴리스에는 지원하는 macOS 버전과 아키텍처, Developer ID 서명과 Apple 공증 여부를 표시합니다.
