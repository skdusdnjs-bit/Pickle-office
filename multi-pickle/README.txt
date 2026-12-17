피클 2개 동시 실행 런처
========================

이 폴더에서 run-pickle-dual.bat 을 더블클릭하면 피클 창 두 개가
화면 왼쪽/오른쪽에 나란히 배치됩니다.

준비
----
1) LD플레이어 또는 블루스택 5 를 설치하고, 멀티 인스턴스를 2개 만들어
   각각 다른 피클 계정으로 로그인해 둡니다.
   (피클 PC 앱이 설치돼 있으면 그 앱과 앱플레이어 1개를 자동으로 추천합니다.)
2) 이 압축을 푼 폴더에 run-pickle-dual.bat 과 pickle-dual-launcher.ps1 이
   함께 있어야 합니다. 둘을 분리하지 마세요.
3) run-pickle-dual.bat 더블클릭.
   Windows 가 "PC 보호" 창을 띄우면 [추가 정보] -> [실행] 을 누릅니다.

명령
----
run-pickle-dual.bat         그냥 실행 (2분할)
run-pickle-dual.bat setup   앱 다시 고르기 / 경로 직접 지정
run-pickle-dual.bat list    찾은 앱과 지금 설정 보기
run-pickle-dual.bat 3       세로 3분할
run-pickle-dual.bat 4       2x2 4분할

설정
----
첫 실행 때 이 폴더에 config.json 이 만들어집니다. 메모장으로 열어
exe 경로만 바꿔도 바로 동작합니다. 예시는 config.example.json 참고.

안내 페이지
-----------
https://skdusdnjs-bit.github.io/Pickle-office/multi-pickle/
