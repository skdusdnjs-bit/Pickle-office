# ❄️ 얼음왕자 합동 비서실

친구 피클들과 함께 쓰는 **얼음 왕국 비서실** 웹페이지입니다.
GitHub Pages로 열리는 정적 페이지 하나(`index.html`)로 동작하고, 실시간 동기화는 무료 **Firebase Realtime Database** 주소를 연결하면 켜집니다.

- 주소: https://skdusdnjs-bit.github.io/Pickle-office/ (대소문자까지 이 주소로 열어야 해요)
- 만든 사람: 왕자님오신날

## 화면

| 탭 | 내용 |
|---|---|
| 🗺️ 오피스 맵 | 얼음 왕국 오피스 그림 위에 방별(지휘실 · 대회의실 · 구직·면접 · 콘텐츠 · 생활지원 · 라운지) 피클 아바타가 모여 있는 보드. 방 이름을 누르면 그 방으로 이동합니다. |
| 💬 회의실 | 공동 안건 메모 + 한 줄 톡(실시간). 내 톡은 오른쪽에 표시되고 ✕로 삭제할 수 있습니다. |
| ✅ 작업실 | 공동 할 일 체크리스트. 담당 지정, 진행률 표시. |
| ❄️ 얼음왕자 오피스 | 부업실(경품·체험단 15건) · 제미나이 문구 · 메모. `ice-office.html`을 화면 안에 그대로 띄우고, 필요하면 새 창으로 크게 엽니다. 오피스 맵 지휘실 자리의 ❄️ 버튼이나 위쪽 ❄️ 아이콘으로도 열립니다. |

## 실시간으로 같이 쓰기 (Firebase, 3분)

1. https://console.firebase.google.com 접속 → 구글 로그인 → **프로젝트 만들기**
2. 왼쪽 **빌드 → Realtime Database** → **데이터베이스 만들기**
3. 위치는 가까운 곳(`asia-southeast1`) → **테스트 모드로 시작**
4. 나오는 주소(`https://…-default-rtdb.firebaseio.com` 또는 `…asia-southeast1.firebasedatabase.app`)를 복사
5. 페이지 오른쪽 위 **⚙ → 실시간 DB 설정**에 붙여넣고 **저장하고 연결**
6. **초대 링크 복사** → 친구에게 보내면 끝. 링크에 DB 주소가 함께 담겨 있어서 받은 사람은 열자마자 같은 비서실로 들어옵니다.

규칙(Rules)은 테스트 모드 그대로:

```json
{
  "rules": {
    ".read": true,
    ".write": true
  }
}
```

> 🔒 **주의**: 이 규칙은 링크를 아는 사람이면 누구나 읽고 쓸 수 있습니다. 이름 · 메모 · 할 일 정도만 적고, 주민번호·계좌·비밀번호 같은 민감한 정보는 적지 마세요. 테스트 모드는 일정 기간 뒤 자동으로 잠길 수 있습니다.

## DB 구조

```
members/<id>   { name, emoji, room, status, lastSeen, joinedAt }
chat/<key>     { name, emoji, text, ts, uid }
todos/<key>    { text, done, by, ts, doneBy, doneTs }
agenda         { text, by, ts }
```

- 접속 표시: 20초마다 `members/<id>/lastSeen` 갱신, 70초 안에 신호가 있으면 "접속 중"
- 동기화: 3초 간격 폴링 (Firebase REST API), 탭이 가려져 있으면 쉼

## 동작 방식

- `?db=<url>` 파라미터 또는 설정 모달로 DB 주소를 지정하면 `localStorage`(`po_db`)에 저장됩니다.
- DB가 없으면 **미리보기 모드**로 동작하며, 모든 내용은 이 기기의 `localStorage`(`po_local`)에만 남습니다.
- 설정 모달의 **로컬 기록 올리기**로 미리보기에서 적은 톡 · 할 일 · 안건을 DB로 옮길 수 있습니다.

## 파일

| 파일 | 설명 |
|---|---|
| `index.html` | 화면 + 로직 전체 (외부 라이브러리 없음) |
| `ice-office.html` | 얼음왕자 오피스 (부업실 이벤트 · 제미나이 직접 호출 · 메모). 혼자 열어도 되는 독립 페이지 |
| `office-bg.jpg` | 얼음 왕국 오피스 배경 (1330×1183) |
| `.nojekyll` | GitHub Pages에서 Jekyll 처리 생략 |
