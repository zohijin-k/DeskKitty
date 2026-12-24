<p align="center"><img src="docs/icon.png" width="108" alt="DeskKitty 고양이 두 마리"></p>
<h1 align="center">DeskKitty</h1>
<p align="center"><strong>바탕화면 위젯과 보조 Dock · macOS 14+ (Apple Silicon) · Windows 11 (미리보기) · 한국어 UI</strong></p>
<p align="center"><strong><a href="https://github.com/zohijin-k/DeskKitty/releases/latest/download/DeskKitty.zip">Mac용 받기</a></strong> · <strong><a href="https://github.com/zohijin-k/DeskKitty/releases/download/v1.4.0-windows.2/DeskKitty-Windows-Setup.exe">Windows용 받기 (미리보기)</a></strong><br>받은 뒤에는 <a href="#zip으로-설치">Mac 설치 방법</a> 또는 <a href="#windows-미리보기">Windows 설치 방법</a>을 따라 하세요.<br><strong>GitHub나 터미널을 써 본 적이 없다면 <a href="docs/EASY-INSTALL.md">쉬운 설치 가이드</a>를 보세요.</strong></p>
<p align="center"><a href="https://github.com/zohijin-k/DeskKitty/releases">릴리스</a> · <a href="#위젯-한눈에-보기">위젯</a> · <a href="#설치">설치</a> · <a href="#배치-예시">배치 예시</a> · <a href="#실행이-차단될-때">실행 문제</a> · <a href="docs/DEVELOPMENT.md">개발 가이드</a> · <a href="LICENSE">MIT</a></p>

## 위젯 한눈에 보기

위젯 9개와 화면 왼쪽에서 열리는 보조 Dock입니다. 각 이미지를 누르면 크게 볼 수 있습니다.

<table>
  <tr>
    <td align="center" width="33%"><a href="docs/widgets/clock.jpg"><img src="docs/widgets/clock.jpg" width="300" alt="오전 9시 41분을 가리키는 플립 시계"></a><br><strong>플립 시계</strong></td>
    <td align="center" width="33%"><a href="docs/widgets/calendar.jpg"><img src="docs/widgets/calendar.jpg" width="300" alt="4월 16일부터 일주일을 보여 주는 달력"></a><br><strong>달력</strong></td>
    <td align="center" width="33%"><a href="docs/widgets/weather.jpg"><img src="docs/widgets/weather.jpg" width="300" alt="서울의 기온과 구름, 최고·최저 기온"></a><br><strong>날씨</strong></td>
  </tr>
  <tr>
    <td align="center" width="33%"><a href="docs/widgets/reminders.jpg"><img src="docs/widgets/reminders.jpg" width="300" alt="남은 할 일 6개와 제목을 표시한 미리 알림"></a><br><strong>미리 알림</strong></td>
    <td align="center" width="33%"><a href="docs/widgets/github.jpg"><img src="docs/widgets/github.jpg" width="300" alt="예시 기여 12건과 GitHub 기여 그래프"></a><br><strong>GitHub 잔디</strong></td>
    <td align="center" width="33%"><a href="docs/widgets/monitor.jpg"><img src="docs/widgets/monitor.jpg" width="300" alt="CPU, 메모리, 메모리 압력과 저장 공간 사용률"></a><br><strong>시스템 모니터</strong></td>
  </tr>
  <tr>
    <td align="center" width="33%"><a href="docs/widgets/folders.jpg"><img src="docs/widgets/folders.jpg" width="300" alt="예시 폴더 세 개를 가로로 정리한 보관함"></a><br><strong>폴더 보관함</strong></td>
    <td align="center" width="33%"><a href="docs/widgets/terminal.jpg"><img src="docs/widgets/terminal.jpg" width="300" alt="예시 명령과 실행 결과가 있는 터미널"></a><br><strong>터미널</strong></td>
    <td align="center" width="33%"><a href="docs/widgets/focus.jpg"><img src="docs/widgets/focus.jpg" width="300" alt="Focus 1회차 25분과 조작 버튼 세 개가 있는 포모도로"></a><br><strong>포모도로</strong></td>
  </tr>
  <tr>
    <td align="center" colspan="3"><a href="docs/widgets/dock.jpg"><img src="docs/widgets/dock.jpg" width="300" alt="시계 왼쪽에 펼친 보조 Dock과 앱 아이콘"></a><br><strong>보조 Dock</strong></td>
  </tr>
</table>

[전체 예시를 한 장으로 보기](docs/widget-gallery.jpg)

이미지는 Mac 버전이며 예시 데이터를 사용했습니다. Windows 화면은 [Windows 안내](windows/README.md)에 있습니다. 날씨, 할 일, 기여 기록, 시스템 수치, 폴더 이름과 터미널 내용은 모두 가상입니다.

## 설치

DeskKitty는 바탕화면 위젯과 보조 Dock을 관리하는 앱입니다. Mac용과 Windows용이 따로 있습니다. **Windows PC라면 [Windows (미리보기)](#windows-미리보기)로 바로 가세요.**

Mac에서는 메뉴 막대에서 앱을 관리합니다. **Apple Silicon(M 시리즈)과 macOS 14 이상**이 필요합니다. Intel Mac은 지원하지 않습니다. 기종과 macOS 버전은  → 이 Mac에 관하여에서 확인할 수 있습니다.

### ZIP으로 설치

1. [최신 릴리스](https://github.com/zohijin-k/DeskKitty/releases/latest)의 **Assets**에서 `DeskKitty.zip`을 받습니다. `Source code` 파일은 직접 빌드할 때 쓰는 소스입니다.
2. 압축을 풀고 `DeskKitty.app`을 응용 프로그램 폴더로 옮긴 뒤 엽니다.
3. **화면 상단 메뉴 막대에 고양이 얼굴**이 보이면 실행된 상태입니다. 하단 Dock에는 앱 아이콘이 나타나지 않습니다.

현재 배포본은 로컬 서명만 적용했으며 Apple Developer ID 서명과 공증을 받지 않았습니다. 첫 실행 시 macOS가 앱을 차단할 수 있습니다.

### 실행이 차단될 때

| 경고 또는 증상 | 확인할 내용 |
| --- | --- |
| 개발자를 확인할 수 없거나 Apple이 악성 소프트웨어 여부를 확인할 수 없음 | 출처가 불확실하면 열지 마세요. 공식 저장소의 코드를 확인한 후 [직접 빌드](#소스-빌드)하는 방법도 있습니다. |
| 앱이 손상되었거나 Mac을 손상시킬 수 있음, 악성 소프트웨어 감지 | 실행을 중단하세요. 보안 경고를 무시하지 말고 경고 문구와 앱 버전을 [이슈](https://github.com/zohijin-k/DeskKitty/issues)에 알려 주세요. |
| 이 Mac에서 지원되지 않음 |  → 이 Mac에 관하여에서 칩과 macOS 버전을 확인합니다. |

첫 번째 경고가 표시된 경우, **공식 배포처에서 받았고 파일이 변조되지 않았다고 확신할 때만** 다음 단계를 진행하세요.

1. 시스템 설정 → 개인정보 보호 및 보안 → 보안으로 이동합니다.
2. DeskKitty 옆 **그래도 열기**를 선택합니다. 버튼은 실행을 시도한 뒤 약 1시간 동안 표시됩니다.
3. 확인 창에서 앱 이름을 확인한 후 **열기**를 선택합니다.

[Apple의 앱 보안 안내](https://support.apple.com/ko-kr/102445) · [버튼 위치와 표시 시간](https://support.apple.com/ko-kr/guide/mac-help/mh40616/mac)

<details>
<summary>다운로드한 ZIP이 배포 파일과 일치하는지 확인하기</summary>

ZIP을 다운로드 폴더에 저장한 경우 터미널에서 다음 명령을 실행합니다.

```sh
shasum -a 256 "$HOME/Downloads/DeskKitty.zip"
```

출력의 첫 64자와 같은 릴리스의 `SHA256SUMS`에 있는 값을 비교합니다. 다르면 그 파일은 열지 마세요. 값이 일치해도 앱의 안전성이나 개발자 신원까지 보장하지는 않습니다.

</details>

### Windows (미리보기)

**Windows 11, 64비트**를 권장합니다. 위젯 9개와 보조 Dock이 모두 들어 있으며 아직 미리보기 버전입니다.

1. [DeskKitty-Windows-Setup.exe](https://github.com/zohijin-k/DeskKitty/releases/download/v1.4.0-windows.2/DeskKitty-Windows-Setup.exe)를 받아 실행합니다. 관리자 권한은 필요하지 않습니다.
2. 바탕 화면에 위젯이 나타나면 설치된 상태입니다. **위젯을 우클릭**하거나 작업 표시줄 오른쪽 **∧ 안의 고양이**를 누르면 메뉴가 열립니다.

설치하지 않고 쓰려면 [DeskKitty-Windows.zip](https://github.com/zohijin-k/DeskKitty/releases/download/v1.4.0-windows.2/DeskKitty-Windows.zip)의 압축을 풀고 `DeskKitty.exe`를 실행합니다.

유료 코드 서명 인증서가 없어서 경고가 나올 수 있습니다. **위 링크에서 받은 파일이 맞을 때만** 다음과 같이 진행하세요.

| 경고 | 진행 방법 |
| --- | --- |
| Edge의 ‘일반적으로 다운로드되지 않습니다’ | 다운로드 목록에서 파일에 마우스를 올리고 **⋯ → 유지**를 누릅니다. 확인 창이 나오면 **자세히 표시 → 그래도 유지**를 누릅니다. |
| ‘Windows의 PC 보호’ | **추가 정보 → 실행**을 누릅니다. |

실행 버튼 없이 차단되면 PC의 스마트 앱 컨트롤이 켜져 있을 수 있습니다. 이 앱 때문에 보안 기능을 끄는 것은 권하지 않습니다.

사용법, Mac 버전과 다른 점, 알려진 한계는 [Windows 안내](windows/README.md)에 있습니다. **이 아래의 설명은 Mac 버전 기준입니다.**

### 소스 빌드

Mac 버전을 빌드하는 방법입니다. Windows 버전은 [Windows 안내](windows/README.md#소스에서-빌드)를 참고하세요.

Xcode 또는 Apple Command Line Tools가 필요합니다. 개발 도구가 없으면 터미널에서 `xcode-select --install`을 실행한 뒤 설치가 끝날 때까지 기다립니다.

```sh
git clone https://github.com/zohijin-k/DeskKitty.git
cd DeskKitty
make build
open .build/DeskKitty.app
```

계속 사용하려면 고양이 메뉴 → **더 보기** → **DeskKitty 종료**를 선택하고 `open .build`로 빌드 폴더를 연 뒤 앱을 응용 프로그램 폴더로 복사합니다. 이후에는 복사한 앱을 엽니다.

## 위젯 설정

처음에는 GitHub 잔디와 터미널이 꺼져 있습니다. 필요 없는 위젯은 메뉴 막대의 고양이 얼굴 → **위젯 관리**에서 하나씩 끕니다. 날씨는 도시를 고르면 표시되고, 미리 알림은 미리보기를 켜기 전까지 바로가기로 동작합니다.

1. 메뉴 막대의 고양이 얼굴을 누르고 **위젯 자유 편집…**을 선택합니다.
2. 위젯 가운데를 끌어 이동하고 모서리를 끌어 크기를 바꿉니다. Shift를 누른 채 조절하면 비율을 유지합니다.
3. **완료** 또는 Return으로 저장하고, Esc로 변경을 취소합니다.
4. **위젯 관리 → 위젯 설정**에서 GitHub 사용자 이름, 날씨 지역, 터미널 시작 폴더와 보조 Dock의 앱을 선택합니다.

| 기능 | 사용하는 방법 |
| --- | --- |
| 플립 시계 | 크기와 배경 불투명도를 메뉴에서 조절합니다. |
| 달력 | 가로로 넓히면 오늘부터 일주일이 표시됩니다. 카드를 누르면 캘린더가 열립니다. |
| 날씨 | 국내 19개 도시 중 하나를 고릅니다. 카드를 누르면 날씨 앱이 열립니다. |
| 미리 알림 | 처음에는 바로가기만 표시합니다. **위젯 관리 → 미리 알림 미리보기**에서 남은 개수, 제목 2~5개 또는 높이에 맞춤을 선택합니다. |
| GitHub 잔디 | **위젯 관리 → 위젯 설정 → GitHub 사용자 이름**에 공개 계정명을 입력하면 기여 기록을 불러옵니다. 빈칸으로 저장하면 연결을 해제합니다. |
| 시스템 모니터 | CPU, 메모리와 저장 공간 사용률을 보고 클릭해서 활성 상태 보기를 엽니다. |
| 폴더 보관함 | 폴더를 끌어 놓거나 ＋를 눌러 추가합니다. 우클릭으로 Finder 열기, 경로 복사 등을 선택합니다. |
| 보조 Dock | 왼쪽 화면 끝에 포인터를 잠깐 대면 열립니다. Finder와 다운로드 외에 앱을 최대 6개까지 지정할 수 있습니다. |
| 터미널 | **위젯 관리 → 터미널**에서 켭니다. 입력 창을 펼치거나 ↻로 시작 폴더로 돌아갈 수 있습니다. |
| 포모도로 | Focus 25분과 Break 5분을 네 번 반복하고, 네 번째 Break는 15분(Long Break)입니다. Break는 자동으로 시작하고 다음 Focus는 재생 버튼을 눌러 시작합니다. 소리는 **위젯 관리 → 포모도로 알림음**에서 끕니다. 앱을 종료하면 처음으로 돌아갑니다. |

**메모리 압력**은 macOS가 알려 주는 상태입니다. Memory 옆의 점은 초록색이면 정상, 노란색이면 주의, 빨간색이면 위험을 뜻합니다. 상태를 읽을 수 없을 때는 회색으로 표시됩니다. Memory 줄에 포인터를 올리면 압력 상태와 사용 중인 RAM, 전체 RAM, 스왑 사용량을 확인할 수 있습니다.

## 배치 예시

![DeskKitty의 플립 시계, GitHub 기여 그래프, CPU와 메모리 및 저장 공간 위젯](docs/preview.png)

### 시계를 키울 때

기본값인 **스마트 배치**에서는 시계 아래쪽 모서리를 끌면 달력이 자리를 내줍니다. 시계를 다시 줄이면 달력도 돌아옵니다. 다른 위젯의 크기는 유지됩니다.

![왼쪽은 작은 시계와 달력, 오른쪽은 시계를 키운 만큼 달력이 아래로 이동한 모습](docs/smart-layout.jpg)

- 드래그 중 **⌥ Option**을 누르고 있으면 잠시 자유롭게 배치할 수 있습니다.
- 계속 직접 배치하려면 편집 막대에서 **자유 배치**를 선택합니다. **위젯 관리 → 크기와 배치 → 배치 방식**에서도 바꿀 수 있습니다.
- **모니터별 배치**는 맥북만 쓸 때와 외장 모니터를 연결했을 때 각각 편집하고 **완료**를 누르면 저장됩니다. 같은 화면 구성을 다시 연결하면 각 모니터의 왼쪽 위를 기준으로 위치를 복원합니다.

### 미리 알림을 더 많이 볼 때

**위젯 관리 → 미리 알림 미리보기 → 위젯 높이에 맞춤**을 선택합니다. 아래 두 위젯은 같은 목록입니다. 글자 크기는 같고, 높이에 따라 보이는 제목 수가 달라집니다. 목록을 모두 표시하고도 공간이 남으면 긴 제목을 두 줄까지 보여 줍니다.

![같은 할 일 12개 중 높이 130pt에서는 5개, 268pt에서는 12개를 표시하는 미리 알림](docs/reminders.jpg)

### 자주 여는 폴더를 모을 때

폴더를 보관함에 끌어 놓으면 원래 경로에 그대로 두고 열 수 있습니다. **위젯 관리 → 보관함 관리 → 보관함 위치**에서 가로 또는 세로 배치를 선택합니다.

![여행 사진, 드로잉, 독서 노트, 레시피, 보관함 폴더의 바로가기를 한 줄로 놓은 예시](docs/folders.jpg)

> **폴더를 제거할 때** ‘보관함에서만 빼기’는 바로가기만 지웁니다. ‘휴지통으로 이동…’을 확인하면 실제 폴더와 내용도 이동합니다. 바탕화면 원본 아이콘 숨김은 기본으로 꺼져 있습니다. 이 옵션을 켰다면 앱을 지우기 전에 메뉴에서 정상 종료해 원본 아이콘을 복원하세요.

## 터미널 단축키

| 키 | 동작 |
| --- | --- |
| Return / Shift + Return | 실행 / 줄바꿈 |
| ⌘ + Return / Esc | 확대·축소 / 접기 |
| ⌃ + C / ⌘ + K | 중지 요청 / 출력 지우기 |

명령은 현재 사용자 권한으로 실행됩니다. 내용을 확인한 명령만 실행하세요. 매번 새 비대화형 zsh를 사용하며 현재 폴더만 다음 명령에 이어집니다. 명령당 출력은 64 KiB까지 표시합니다. 비밀번호 입력이나 대화형 도구가 필요하다면 왼쪽 위 터미널 아이콘으로 같은 폴더에서 macOS 터미널을 여세요.

## 데이터와 권한

- **설정** — 화면 구성별 배치와 디스플레이 식별자, 폴더 북마크, 앱 경로 및 공개 기여 캐시를 이 Mac에 저장합니다. 애플리케이션 자체의 분석 서버는 없습니다.
- **미리 알림** — 미리보기를 켜면 macOS에서 전체 접근 권한을 요청할 수 있습니다. 표시를 위해 읽기만 하며 제목을 외부에 보내지 않습니다.
- **날씨** — 도시를 고르면 해당 도시의 대표 좌표로 [Open-Meteo](https://open-meteo.com/)에 요청합니다. 기기의 위치 정보는 사용하지 않습니다. 날씨 데이터는 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)을 따릅니다. 상업적 서비스에 통합하기 전 [API 이용 조건](https://open-meteo.com/en/terms)을 확인하세요.
- **GitHub** — 계정을 설정한 경우에만 공개 기여 페이지를 조회합니다. 비밀번호나 토큰은 필요 없습니다. GitHub 페이지 형식 변경이나 접속 제한으로 갱신이 일시 중단될 수 있습니다.
- **터미널** — 명령과 출력은 DeskKitty에서 별도 기록 파일로 저장하지 않습니다. 실행한 명령 자체는 파일을 변경하거나 네트워크에 접속할 수 있습니다.

## 자주 묻는 질문

**재시동 후 위젯이 사라졌다면** 응용 프로그램에서 DeskKitty를 다시 엽니다. 매번 자동으로 열려면 시스템 설정 → 일반 → 로그인 항목 및 확장 프로그램에서 DeskKitty를 로그인 시 열기에 추가하세요. macOS 버전에 따라 메뉴 이름이 조금 다릅니다.

**위젯이 겹치거나 보이지 않는다면** **위젯 관리**에서 해당 위젯이 켜져 있는지 먼저 확인합니다. 위치를 초기화하려면 **위젯 관리 → 크기와 배치 → 기본 위치로 되돌리기**를 선택하세요. 현재 화면 구성에 저장한 배치가 초기화됩니다.

**폴더 아이콘이 사라졌다면** 앱을 다시 엽니다. 시작할 때 마지막으로 숨긴 폴더를 확인하고 현재 보관함 설정을 다시 적용합니다. **위젯 관리 → 보관함 관리 → 원본 폴더 아이콘 복구**를 누르면 자동 숨김이 꺼집니다. 바탕화면 안에서 이름을 바꾼 폴더도 확인합니다. 바탕화면 밖으로 옮긴 폴더나 접근 권한이 없는 폴더는 자동으로 찾지 못할 수 있습니다.

**문제 기록과 제보** 고양이 메뉴 → **더 보기 → 버그 기록…**에서 어떤 동작을 했고 무슨 일이 생겼는지 적고 저장하세요. **기록 폴더 열기**에서 이전 기록을 볼 수 있습니다. 날짜, 앱과 시스템 버전, 화면 크기가 들어간 텍스트 파일은 이 Mac의 `~/Library/Application Support/DeskKitty/Bug Notes`에만 저장됩니다. 공개하려면 개인 정보를 지운 뒤 [오류 제보 양식](https://github.com/zohijin-k/DeskKitty/issues/new?template=bug.yml)에 필요한 내용만 옮겨 주세요.

## 기여와 라이선스

[기여 안내](CONTRIBUTING.md)와 [개발 가이드](docs/DEVELOPMENT.md)에서 빌드와 테스트 방법을 확인할 수 있습니다. 코드는 [MIT](LICENSE)로 배포합니다. 두 고양이 앱 아이콘의 사용 범위는 [아이콘 사용 안내](Resources/ARTWORK.md)를 참고하세요.
