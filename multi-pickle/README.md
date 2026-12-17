# 피클 2개 동시 실행 런처

피클을 PC에서 두 개 이상 나란히 띄우는 무료 런처입니다.
유료 멀티 프로그램(피클모아 등) 없이 **공식 피클 Windows 앱 + 안드로이드 앱플레이어**,
또는 **앱플레이어 멀티 인스턴스 2개**를 더블클릭 한 번으로 화면 좌우에 딱 맞춰 배치합니다.

- 안내 페이지: https://skdusdnjs-bit.github.io/Pickle-office/multi-pickle/

## 파일

| 파일 | 설명 |
|---|---|
| `run-pickle-dual.bat` | 더블클릭용 진입점 (ASCII, CRLF). PowerShell 5.1을 `-ExecutionPolicy Bypass`로 호출합니다. |
| `pickle-dual-launcher.ps1` | 실제 동작 스크립트 (UTF-8 **with BOM**, CRLF). |
| `config.example.json` | 설정 예시. 첫 실행 때 `config.json`이 자동 생성됩니다. |
| `pickle-dual.zip` | 위 파일들을 묶은 일괄 다운로드용 압축 파일. |

## 쓰는 법

1. 앱플레이어(LD플레이어 또는 블루스택 5)에 피클을 설치하고, 멀티 인스턴스를 2개 만들어 각각 다른 계정으로 로그인합니다.
   (피클 공식 PC 앱이 설치돼 있으면 PC 앱 + 앱플레이어 1개 조합을 자동으로 추천합니다.)
2. `run-pickle-dual.bat`과 `pickle-dual-launcher.ps1`을 **같은 폴더**에 둡니다.
3. `run-pickle-dual.bat`을 더블클릭합니다. SmartScreen이 뜨면 **추가 정보 → 실행**.

```
run-pickle-dual.bat          그냥 실행(2분할)
run-pickle-dual.bat setup    앱 다시 고르기 / 경로 직접 지정
run-pickle-dual.bat list     찾은 앱과 지금 설정 보기
run-pickle-dual.bat 3        세로 3분할
run-pickle-dual.bat 4        2×2 4분할
```

## 동작 방식

- 설치 경로·레지스트리·바로가기·실행 중인 프로세스에서 LD플레이어(`dnplayer.exe`),
  블루스택 5(`HD-Player.exe`, `bluestacks.conf`의 인스턴스 이름 파싱), 피클 PC 앱(시작 메뉴/MSIX 포함)을 찾습니다.
- 찾은 결과는 `config.json`에 저장하고 다음 실행부터 그대로 씁니다. 경로가 사라졌으면 자동으로 다시 찾고,
  원래 파일은 `config.json.bak`으로 남깁니다.
- 이미 떠 있는 창은 새로 실행하지 않고 위치만 다시 정렬합니다.
- `SetProcessDPIAware` + `MonitorFromPoint/GetMonitorInfo`로 주 모니터의 작업 영역(작업 표시줄 제외)을 구하고,
  `MoveWindow`/`SetWindowPos`로 왼쪽 절반·오른쪽 절반에 맞춥니다. 최대 60초 동안 창 핸들을 폴링합니다.

## 안전

인터넷 전송, 계정 정보 수집, 레지스트리 쓰기, 자동 로그인·결제, 파일 삭제를 하지 않습니다.
이 폴더에 `config.json`(설정) 하나만 만듭니다. 폴더를 지우면 흔적 없이 끝납니다.
