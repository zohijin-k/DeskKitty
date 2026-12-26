<p align="center"><img src="docs/icon.png" width="96" alt="DeskKitty 고양이 두 마리"></p>

<h1 align="center">DeskKitty</h1>

바탕화면에 시계, 달력, 날씨, 할 일을 띄워 두는 무료 위젯 앱입니다. 마음에 드는 위젯만 골라 켜고, 원하는 자리에 원하는 크기로 놓을 수 있습니다. 회원 가입은 필요 없습니다.

| 내 컴퓨터 | 받기 | 필요한 환경 |
| --- | --- | --- |
| Mac | [**Mac용 받기**](https://github.com/zohijin-k/DeskKitty/releases/latest/download/DeskKitty.zip) | Apple Silicon(M1 이후), macOS 14 이상 |
| Windows | [**Windows용 받기**](https://github.com/zohijin-k/DeskKitty/releases/download/v1.4.0-windows.10/DeskKitty-Windows-Setup.exe) (미리보기) | Windows 11, 64비트 권장 |

**GitHub가 처음이라면 [쉬운 설치 가이드](docs/EASY-INSTALL.md)를 보세요.** 어디를 눌러야 하는지 하나씩 알려 드립니다. 터미널은 몰라도 괜찮습니다.

바로 가기: [위젯 구경하기](#위젯-한눈에-보기) · [설치](#설치) · [처음 설정하기](#처음-설정하기) · [배치 예시](#배치-예시) · [친구에게 알려 주기](#친구에게-알려-주기) · [자주 묻는 질문](#자주-묻는-질문) · [개발자 안내](#개발자를-위한-안내)

▶ 표시가 있는 줄을 누르면 자세한 설명이 펼쳐집니다.

## 위젯 한눈에 보기

위젯 10개와 화면 왼쪽에서 열리는 보조 Dock이 들어 있습니다. 이미지를 누르면 크게 볼 수 있습니다.

<table>
  <tr>
    <td width="33%" valign="top"><a href="docs/widgets/clock.jpg"><img src="docs/widgets/clock.jpg" width="300" alt="오전 9시 41분을 가리키는 플립 시계"></a><br><strong>플립 시계</strong><br>멀리서도 잘 보이는 큰 시계</td>
    <td width="33%" valign="top"><a href="docs/widgets/calendar.jpg"><img src="docs/widgets/calendar.jpg" width="300" alt="4월 16일부터 일주일을 보여 주는 달력"></a><br><strong>달력</strong><br>오늘 날짜와 다가오는 요일</td>
    <td width="33%" valign="top"><a href="docs/widgets/weather.jpg"><img src="docs/widgets/weather.jpg" width="300" alt="서울의 기온과 구름, 최고·최저 기온"></a><br><strong>날씨</strong><br>고른 도시의 지금 날씨와 기온</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="docs/widgets/reminders.jpg"><img src="docs/widgets/reminders.jpg" width="300" alt="남은 할 일 6개와 제목을 표시한 미리 알림"></a><br><strong>미리 알림</strong><br>남은 할 일 목록. Windows에서는 ‘일정’</td>
    <td width="33%" valign="top"><a href="docs/widgets/github.jpg"><img src="docs/widgets/github.jpg" width="300" alt="예시 기여 12건과 GitHub 기여 그래프"></a><br><strong>GitHub 잔디</strong><br>개발자를 위한 공개 기여 기록</td>
    <td width="33%" valign="top"><a href="docs/widgets/monitor.jpg"><img src="docs/widgets/monitor.jpg" width="300" alt="CPU, 메모리, 메모리 압력과 저장 공간 사용률"></a><br><strong>시스템 모니터</strong><br>CPU, 메모리, 저장 공간 사용량</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="docs/widgets/folders.jpg"><img src="docs/widgets/folders.jpg" width="300" alt="예시 폴더 세 개를 가로로 정리한 보관함"></a><br><strong>폴더 보관함</strong><br>자주 여는 폴더를 한곳에</td>
    <td width="33%" valign="top"><a href="docs/widgets/terminal.jpg"><img src="docs/widgets/terminal.jpg" width="300" alt="예시 명령과 실행 결과가 있는 터미널"></a><br><strong>터미널</strong><br>바탕화면에서 바로 명령 실행</td>
    <td width="33%" valign="top"><a href="docs/widgets/focus.jpg"><img src="docs/widgets/focus.jpg" width="300" alt="Focus 1회차 25분과 조작 버튼 세 개가 있는 포모도로"></a><br><strong>포모도로</strong><br>25분 집중하고 5분 쉬는 타이머</td>
  </tr>
  <tr>
    <td width="33%" valign="top"><a href="docs/widgets/todo.jpg"><img src="docs/widgets/todo.jpg" width="300" alt="학교 공부와 식물 관찰로 나눈 할 일과 고양이 얼굴 모양의 체크박스"></a><br><strong>To do list</strong><br>할 일을 날짜와 분류별로 적고 고양이를 눌러 체크</td>
    <td width="33%" valign="top"><a href="docs/widgets/dock.jpg"><img src="docs/widgets/dock.jpg" width="300" alt="시계 왼쪽에 펼친 보조 Dock과 앱 아이콘"></a><br><strong>보조 Dock</strong><br>화면 왼쪽 끝에 포인터를 대면 열리는 앱 모음</td>
    <td width="33%" valign="top">GitHub 잔디, 터미널과 To do list는 처음에 꺼져 있습니다. 필요할 때만 켜면 됩니다.<br><br><a href="docs/widget-gallery.jpg">전체 예시를 한 장으로 보기</a></td>
  </tr>
</table>

이미지는 Mac 버전이고, 안에 보이는 날씨와 할 일, 폴더 이름 등은 모두 예시입니다. Windows 화면은 [Windows 안내](windows/README.md)에서 볼 수 있습니다.

## 설치

### Mac

1. [DeskKitty.zip](https://github.com/zohijin-k/DeskKitty/releases/latest/download/DeskKitty.zip)을 받아 압축을 풉니다.
2. 고양이 그림의 `DeskKitty.app`을 **응용 프로그램** 폴더로 옮기고 엽니다.
3. **화면 맨 위 메뉴 막대에 고양이 얼굴**이 보이면 성공입니다. 화면 아래 Dock에는 아이콘이 나타나지 않습니다.

Intel Mac에서는 쓸 수 없습니다. 칩과 macOS 버전은 화면 왼쪽 위 **사과 모양 → 이 Mac에 관하여** 메뉴에서 확인합니다.

### 실행이 차단될 때

Apple의 유료 개발자 인증(Developer ID 서명과 공증)을 받지 않아서, Mac에서 처음 열 때 막힐 수 있습니다. **앱이 손상되었다거나 악성 소프트웨어라고 나오면 열지 마세요.**

<details>
<summary><strong>Mac에서 앱이 열리지 않을 때 여는 방법</strong></summary>

먼저 어떤 문구가 나왔는지 확인합니다.

| 이런 문구가 나오면 | 이렇게 하세요 |
| --- | --- |
| 개발자를 확인할 수 없음, Apple이 악성 소프트웨어 여부를 확인할 수 없음 | 이 페이지에서 받은 파일이 맞다면 아래 순서대로 열 수 있습니다. 어디서 받았는지 모르겠다면 열지 마세요. |
| 앱이 손상됨, Mac을 손상시킬 수 있음, 악성 소프트웨어 감지 | **열지 마세요.** 나온 문구와 앱 버전을 [이슈](https://github.com/zohijin-k/DeskKitty/issues)에 알려 주세요. |
| 이 Mac에서 지원되지 않음 | **사과 모양 → 이 Mac에 관하여** 메뉴에서 칩과 macOS 버전을 확인합니다. |

첫 번째 문구가 나왔고 **이 페이지에서 받은 파일이 확실할 때만** 다음과 같이 엽니다.

1. **시스템 설정 → 개인정보 보호 및 보안** 화면에서 아래쪽 **보안** 항목까지 내려갑니다.
2. DeskKitty 옆의 **그래도 열기** 버튼을 누릅니다. 이 버튼은 앱을 열어 본 뒤 약 1시간 동안만 보입니다.
3. 확인 창에서 앱 이름을 확인하고 **열기** 버튼을 누릅니다.

더 자세한 설명은 [Apple의 앱 보안 안내](https://support.apple.com/ko-kr/102445)와 [버튼 위치 안내](https://support.apple.com/ko-kr/guide/mac-help/mh40616/mac)에 있습니다.

</details>

<details>
<summary><strong>받은 파일이 배포한 파일과 같은지 확인하는 방법</strong></summary>

다운로드 폴더에 ZIP이 있을 때 터미널에서 다음 명령을 실행합니다.

```sh
shasum -a 256 "$HOME/Downloads/DeskKitty.zip"
```

나온 값의 첫 64자를 같은 [릴리스](https://github.com/zohijin-k/DeskKitty/releases/latest)의 `SHA256SUMS`에 있는 값과 비교합니다. 다르면 그 파일은 열지 마세요. 값이 같다는 것은 파일이 바뀌지 않았다는 뜻이고, 앱의 안전성이나 개발자 신원까지 보장하지는 않습니다.

</details>

### Windows (미리보기)

1. [DeskKitty-Windows-Setup.exe](https://github.com/zohijin-k/DeskKitty/releases/download/v1.4.0-windows.10/DeskKitty-Windows-Setup.exe) 파일을 받아 실행합니다. 관리자 권한은 필요 없습니다.
2. 바탕 화면에 위젯이 나타나면 성공입니다. **위젯을 우클릭**하면 메뉴가 열립니다.

위젯 10개와 보조 Dock이 들어 있습니다. 아직 미리보기 버전이라 어색한 부분이 있을 수 있습니다.

<details>
<summary><strong>Windows에서 경고가 나올 때</strong></summary>

유료 코드 서명 인증서가 없어서 경고가 나올 수 있습니다. **위 링크에서 받은 파일이 맞을 때만** 다음과 같이 진행하세요.

| 이런 경고가 나오면 | 이렇게 하세요 |
| --- | --- |
| Edge의 ‘일반적으로 다운로드되지 않습니다’ | 다운로드 목록에서 파일에 마우스를 올리고 **⋯ → 유지**, 창이 더 나오면 **자세히 표시**를 누르고 같은 창 아래쪽의 **그래도 계속** 또는 **그래도 유지** |
| ‘Windows의 PC 보호’ | **추가 정보 → 실행** |

실행 버튼 없이 막히면 PC의 스마트 앱 컨트롤이 켜져 있을 수 있습니다. 이 앱 때문에 보안 기능을 끄는 것은 권하지 않습니다.

</details>

<details>
<summary><strong>설치하지 않고 쓰는 방법</strong></summary>

[DeskKitty-Windows.zip](https://github.com/zohijin-k/DeskKitty/releases/download/v1.4.0-windows.10/DeskKitty-Windows.zip)의 압축을 풀고 `DeskKitty.exe`를 실행합니다.

</details>

## 처음 설정하기

모든 설정은 고양이 메뉴에서 합니다.

- **Mac**: 화면 맨 위 메뉴 막대의 **고양이 얼굴**을 누릅니다.
- **Windows**: **위젯을 우클릭**하거나 작업 표시줄 오른쪽 **∧** 안의 고양이를 누릅니다.

| 하고 싶은 일 | Mac | Windows |
| --- | --- | --- |
| 위젯 켜고 끄기 | **위젯 관리**에서 이름 누르기 | **위젯 켜고 끄기** |
| 옮기고 크기 바꾸기 | **위젯 자유 편집…** | **위젯 자유 편집…** |
| 날씨 지역 고르기 | **위젯 관리 → 위젯 설정 → 날씨 지역** | **위젯 설정 → 날씨 지역** |
| 처음 배치로 돌아가기 | **위젯 관리 → 크기와 배치 → 기본 위치로 되돌리기** | **크기와 배치 → 기본 위치로 되돌리기** |

위젯은 하나씩 따로 켜고 끌 수 있습니다. 하나를 꺼도 나머지는 그 자리에 그대로 있습니다.

<details>
<summary><strong>위젯을 옮기고 크기를 바꾸는 방법</strong></summary>

1. 메뉴에서 **위젯 자유 편집…** 항목을 누릅니다.
2. 위젯 가운데를 끌면 옮겨지고, 모서리를 끌면 크기가 바뀝니다.
3. **완료**를 누르면 저장되고, Esc를 누르면 취소됩니다.

Mac에서는 Shift를 누른 채 모서리를 끌면 비율이 유지됩니다.

</details>

<details>
<summary><strong>위젯별 사용법 (Mac)</strong></summary>

| 위젯 | 사용하는 방법 |
| --- | --- |
| 플립 시계 | 크기와 배경 불투명도를 메뉴에서 조절합니다. |
| 달력 | 가로로 넓히면 오늘부터 일주일이 보입니다. 누르면 캘린더가 열립니다. |
| 날씨 | 국내 19개 도시 중 하나를 고르면 표시됩니다. 누르면 날씨 앱이 열립니다. |
| 미리 알림 | 처음에는 바로가기만 보입니다. **위젯 관리 → 미리 알림 미리보기**에서 남은 개수, 제목 2~5개 또는 높이에 맞춤을 고를 수 있습니다. |
| To do list | **위젯 관리 → To do list**에서 켭니다. **＋**로 적고 고양이 얼굴을 눌러 체크합니다. 다른 곳을 누르면 할 일과 분류를 고치는 창이 열립니다. **할 일은 적은 날짜에 남고 다음 날로 넘어가지 않습니다.** 지난 일은 <strong>‹</strong>나 날짜를 눌러 찾고, 창에서 **⋯ → 오늘로 옮기기**를 누르면 오늘 할 일이 됩니다. 미리 알림 앱과는 따로 저장됩니다. |
| GitHub 잔디 | **위젯 관리 → 위젯 설정 → GitHub 사용자 이름** 메뉴에 공개 계정명을 입력하면 기여 기록을 불러옵니다. 빈칸으로 저장하면 연결이 해제됩니다. |
| 시스템 모니터 | CPU, 메모리, 저장 공간 사용률을 보여 줍니다. 누르면 활성 상태 보기가 열립니다. |
| 폴더 보관함 | 폴더를 끌어 놓거나 ＋를 눌러 추가합니다. 우클릭하면 Finder에서 열기, 경로 복사 등을 할 수 있습니다. |
| 보조 Dock | 화면 왼쪽 끝에 포인터를 잠깐 대면 열립니다. Finder와 다운로드 외에 앱을 6개까지 넣을 수 있습니다. |
| 터미널 | **위젯 관리 → 터미널**에서 켭니다. 입력 창을 펼치거나 ↻ 버튼으로 시작 폴더로 돌아갈 수 있습니다. **＋**를 누르면 창을 4개까지 열 수 있고, 창마다 폴더와 출력이 따로입니다. |
| 포모도로 | 25분 집중(Focus)과 5분 휴식(Break)을 네 번 반복하고, 네 번째는 15분(Long Break) 쉽니다. 휴식은 자동으로 시작하고, 다음 집중은 재생 버튼을 눌러 시작합니다. 소리는 **위젯 관리 → 포모도로 알림음**에서 끕니다. 앱을 종료하면 처음으로 돌아갑니다. |

터미널 시작 폴더와 보조 Dock에 넣을 앱도 **위젯 관리 → 위젯 설정**에서 고릅니다.

**메모리 압력**은 macOS가 알려 주는 상태입니다. Memory 옆의 점이 초록색이면 정상, 노란색이면 주의, 빨간색이면 위험이고, 상태를 읽을 수 없으면 회색입니다. Memory 줄에 포인터를 올리면 압력 상태와 사용 중인 RAM, 전체 RAM, 스왑 사용량을 볼 수 있습니다.

</details>

Windows의 위젯별 사용법과 Mac 버전과 다른 점은 [Windows 안내](windows/README.md)에 있습니다.

## 배치 예시

![DeskKitty의 플립 시계, GitHub 기여 그래프, CPU와 메모리 및 저장 공간 위젯](docs/preview.png)

아래 예시는 Mac 버전 기준입니다.

<details>
<summary><strong>시계를 크게 키우고 싶을 때</strong></summary>

시계 아래쪽 모서리를 끌어 키우면 달력이 자리를 비켜 줍니다. 시계를 다시 줄이면 달력도 돌아옵니다. 이 기능이 **스마트 배치**이고 처음부터 켜져 있습니다.

![왼쪽은 작은 시계와 달력, 오른쪽은 시계를 키운 만큼 달력이 아래로 이동한 모습](docs/smart-layout.jpg)

- 끄는 동안 **⌥ Option** 키를 누르고 있으면 잠시 자유롭게 놓을 수 있습니다.
- 항상 직접 놓고 싶다면 편집 막대에서 **자유 배치**를 고릅니다. **위젯 관리 → 크기와 배치 → 배치 방식**에서도 바꿀 수 있습니다.
- 맥북만 쓸 때와 외장 모니터를 연결했을 때의 배치를 따로 기억합니다. 각각 편집하고 **완료**를 누르면, 같은 모니터를 다시 연결했을 때 그 배치로 돌아옵니다.

</details>

<details>
<summary><strong>할 일을 더 많이 보고 싶을 때</strong></summary>

**위젯 관리 → 미리 알림 미리보기 → 위젯 높이에 맞춤**을 고른 뒤 위젯을 세로로 늘립니다. 글자 크기는 그대로이고 보이는 할 일이 늘어납니다. 공간이 남으면 긴 제목은 두 줄까지 보여 줍니다.

![같은 할 일 12개 중 높이 130pt에서는 5개, 268pt에서는 12개를 표시하는 미리 알림](docs/reminders.jpg)

</details>

<details>
<summary><strong>자주 여는 폴더를 모으고 싶을 때</strong></summary>

폴더를 보관함에 끌어 놓습니다. 폴더는 원래 자리에 그대로 있고, 보관함에는 바로가기만 생깁니다. 가로나 세로로 놓으려면 **위젯 관리 → 보관함 관리 → 보관함 위치**에서 고릅니다.

![여행 사진, 드로잉, 독서 노트, 레시피, 보관함 폴더의 바로가기를 한 줄로 놓은 예시](docs/folders.jpg)

바탕화면의 원본 아이콘을 숨기는 옵션은 처음에 꺼져 있습니다. 이 옵션을 켰다면, 앱을 지우기 전에 메뉴에서 **DeskKitty 종료**를 눌러 원본 아이콘을 되돌리세요.

</details>

> **폴더를 뺄 때 주의하세요.** ‘보관함에서만 빼기’는 바로가기만 지웁니다. ‘휴지통으로 이동…’을 확인하면 **실제 폴더와 안의 파일도 휴지통으로 이동합니다.**

## 친구에게 알려 주기

GitHub를 모르는 친구에게는 아래 메시지를 복사해서 보내 보세요. 오른쪽 위 복사 버튼을 누르면 한 번에 복사됩니다.

```text
바탕화면에 시계, 날씨, 할 일을 띄워 주는 무료 앱이야 🐱
회원 가입 없이 쓸 수 있고, 필요한 위젯만 골라서 켜면 돼.

노트북이나 PC에서 이 링크를 열고 순서대로 따라 해 봐. (Windows, Mac)
https://github.com/zohijin-k/DeskKitty/blob/main/docs/EASY-INSTALL.md

설치하다가 경고 창이 나오면 가이드에 있는 경고인지 먼저 확인해 줘.
막히면 그 화면을 찍어서 나한테 보내 줘!
```

## 자주 묻는 질문

<details>
<summary><strong>컴퓨터를 껐다 켰더니 위젯이 사라졌습니다</strong></summary>

앱을 다시 열면 됩니다. 켤 때마다 자동으로 띄우려면 다음과 같이 설정하세요.

- **Mac**: **시스템 설정 → 일반 → 로그인 항목 및 확장 프로그램**에서 DeskKitty를 **로그인 시 열기**에 추가합니다. macOS 버전에 따라 메뉴 이름이 조금 다릅니다.
- **Windows**: 메뉴에서 **Windows 시작 시 실행**을 켭니다.

</details>

<details>
<summary><strong>위젯이 겹치거나 보이지 않습니다</strong></summary>

메뉴에서 그 위젯이 켜져 있는지 먼저 확인하세요. 그래도 이상하면 **크기와 배치 → 기본 위치로 되돌리기**를 누릅니다. 지금 화면에 저장한 배치가 초기화됩니다.

</details>

<details>
<summary><strong>바탕화면의 폴더 아이콘이 사라졌습니다 (Mac)</strong></summary>

앱을 다시 열면 마지막으로 숨긴 폴더를 확인하고 현재 보관함 설정을 다시 적용합니다. 폴더를 다시 보이게 하려면 **위젯 관리 → 보관함 관리 → 원본 폴더 아이콘 복구**를 누르세요. 자동 숨김도 함께 꺼집니다.

바탕화면 안에서 이름만 바꾼 폴더는 찾을 수 있지만, 다른 곳으로 옮겼거나 접근 권한이 없는 폴더는 찾지 못할 수 있습니다.

</details>

<details>
<summary><strong>문제가 생겼을 때 어떻게 알리나요?</strong></summary>

[오류 제보 양식](https://github.com/zohijin-k/DeskKitty/issues/new?template=bug.yml)에 어떤 동작을 했고 무슨 일이 생겼는지 적어 주세요. 누구나 볼 수 있는 곳이니 이름, 경로, 할 일 같은 개인 정보는 지워 주세요.

Mac에서는 고양이 메뉴의 **더 보기 → 버그 기록…** 메뉴로 먼저 메모해 둘 수 있습니다. 날짜, 앱과 시스템 버전, 화면 크기가 함께 적히고, 이 기록은 내 Mac의 `~/Library/Application Support/DeskKitty/Bug Notes`에만 저장됩니다. 이전 기록은 **기록 폴더 열기**에서 볼 수 있습니다.

</details>

## 데이터와 권한

앱이 사용 기록을 모아 보내는 서버는 없습니다. 날씨와 GitHub 잔디는 도시나 계정 이름을 설정했을 때만 인터넷에서 정보를 받아 옵니다.

<details>
<summary><strong>저장하는 정보와 필요한 권한 (Mac)</strong></summary>

- **설정**: 화면별 배치와 디스플레이 식별자, 폴더 바로가기, 앱 경로, 공개 기여 기록의 사본을 내 Mac에만 저장합니다.
- **To do list**: 적은 내용은 내 Mac의 `~/Library/Application Support/org.deskkitty.desktop/today.json`에만 저장합니다. 앱을 지워도 이 파일은 남으므로 필요 없으면 직접 지우세요.
- **미리 알림**: 미리보기를 켜면 macOS가 전체 접근 권한을 물을 수 있습니다. 화면에 보여 주려고 읽기만 하고, 제목을 외부로 보내지 않습니다.
- **날씨**: 고른 도시의 대표 좌표로 [Open-Meteo](https://open-meteo.com/)에 날씨를 요청합니다. 내 위치 정보는 쓰지 않습니다. 날씨 데이터는 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)을 따르며, 상업적 서비스에 넣으려면 [API 이용 조건](https://open-meteo.com/en/terms)을 먼저 확인하세요.
- **GitHub**: 계정 이름을 입력했을 때만 공개 기여 페이지를 읽습니다. 비밀번호나 토큰은 필요 없습니다. GitHub 페이지가 바뀌거나 접속이 제한되면 잠시 갱신되지 않을 수 있습니다.
- **터미널**: 입력한 명령과 결과를 따로 저장하지 않습니다. 다만 실행한 명령 자체는 파일을 바꾸거나 인터넷에 접속할 수 있습니다.

</details>

Windows 버전의 저장 위치는 [Windows 안내](windows/README.md#알려진-한계)에 있습니다.

## 개발자를 위한 안내

### 소스 빌드

<details>
<summary><strong>Mac 버전을 직접 빌드하는 방법</strong></summary>

Xcode 또는 Apple Command Line Tools가 필요합니다. 없다면 `xcode-select --install`을 실행하고 설치가 끝난 뒤 진행하세요.

```sh
git clone https://github.com/zohijin-k/DeskKitty.git
cd DeskKitty
make build
open .build/DeskKitty.app
```

계속 쓰려면 고양이 메뉴에서 앱을 종료한 뒤, `open .build`로 빌드 폴더를 열어 앱을 응용 프로그램 폴더로 복사하고 그 앱을 엽니다.

</details>

Windows 버전을 빌드하는 방법은 [Windows 안내](windows/README.md#소스에서-빌드)에 있습니다.

### 터미널 단축키

<details>
<summary><strong>터미널 위젯의 단축키와 제한 (Mac)</strong></summary>

| 키 | 동작 |
| --- | --- |
| Return / Shift + Return | 실행 / 줄바꿈 |
| ⌘ + Return / Esc | 확대·축소 / 접기 |
| ⌃ + C / ⌘ + K | 중지 요청 / 출력 지우기 |
| ⌘ + N / ⌘ + W | 새 터미널 창 / 창 닫기(두 개 이상일 때) |

명령은 현재 사용자 권한으로 실행되므로 내용을 아는 명령만 실행하세요. 매번 새 비대화형 zsh를 쓰고, 현재 폴더만 다음 명령에 이어집니다. 출력은 명령당 64 KiB까지 보여 줍니다. 비밀번호 입력이나 대화형 도구가 필요하면 왼쪽 위 터미널 아이콘을 눌러 같은 폴더에서 macOS 터미널을 여세요.

</details>

### 기여와 라이선스

작은 문서 수정도 환영합니다. [기여 안내](CONTRIBUTING.md)와 [개발 가이드](docs/DEVELOPMENT.md)에 빌드와 테스트 방법이 있습니다. 지난 버전은 [릴리스 목록](https://github.com/zohijin-k/DeskKitty/releases)에서 볼 수 있습니다.

코드는 [MIT 라이선스](LICENSE)로 공개합니다. 두 고양이 앱 아이콘에는 [별도의 사용 조건](Resources/ARTWORK.md)이 있습니다.
