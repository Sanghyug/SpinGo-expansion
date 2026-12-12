# SpinGo 인트로·안내·원숭이 적용 결과 — 2026-12-10

## 작업 기준

실제 저장소: `C:\Users\parki\spingo_renewal`.
작업 시작 시 로컬 HEAD와 원격 `codex/spingo-circus-renewal`은 모두 `a99c961cddabac1ca89fec49d3266e59de911f22`였다.
기존 Android 빌드 설정, debug manifest, 생성된 플랫폼 파일, 삭제된 소스 ZIP 및 기존 APK는 이번 커밋에 포함하지 않는다.

## 변경 파일과 동작

- `lib/renewal/circus_intro.dart`: 새 커튼 배경, 두 줄 이름, 시작·안내 버튼, 저작권·음소거. 문구는 `assets/intro/strings_ko.json`에서 로드한다. 안내는 별도 route이며 게임 페이지를 생성하지 않는다. 5장 수동 이동, 이전 비활성, 닫기·시스템 뒤로가기·마지막 복귀, 재진입 1장부터 제공한다. 작은 화면·확대 글자는 스크롤 가능하다.
- `lib/renewal/circus_game.dart`: 전체 이름, 250ms 배경 크로스페이드(모션 감소 시 즉시), 얼굴 3종 로드·해제. 기존 새 판 생성과 중복 시작 방지 경로를 유지한다.
- `lib/renewal/circus_monkey.dart`: 기존 관절에 정면·사선·옆면 얼굴 적용. 알파 가시 영역으로 자르고 원래 종횡비를 보존한다. 전체 몸체를 방향에 맞춰 반전하고 실제 손 좌표는 역변환하므로 접점을 유지한다. 몸·팔 → 실제 막대 → 손의 기존 레이어 순서를 유지한다. 전신 키 포즈는 참고 자산으로 등록했으며 걷기 연속 프레임으로 사용하지 않았다.
- `lib/renewal/circus_painter.dart`: 새 얼굴 전달. 막대·손 접점 계산은 변경하지 않았다.
- `pubspec.yaml`: 에셋 등록, `1.2.1+9`.
- `assets/intro`, `assets/tutorial`, `assets/monkey`: 제공 패키지 자산.
- `test/renewal/circus_handoff_test.dart`: 안내 이동·재진입·뒤로가기·글자 확대 및 화면 증거 생성.
- `test/renewal/circus_dec10_test.dart`: 문구 비동기 로드를 기다리도록 보완.

## 회귀 테스트

`flutter test test/renewal --no-pub --reporter expanded`: **69 통과, 3 capture 전용 테스트 생략**.
`flutter test test/renewal/circus_handoff_test.dart --no-pub --reporter expanded --dart-define=SPINGO_CAPTURE=true`: **5 통과**.
연속 시작 탭, 공연 나가기, 입력 영역·포인터 hold/swipe, 실제 휜 막대 접점 수치의 기존 회귀 테스트를 포함한다.
화면 검증: 640×360, 915×412, 2340×1080 및 640×360 글자 2배 확대.
증거는 `docs/evidence/handoff-20261210/`에 저장했다. 테스트 화면·포즈 시트이며 실기기 영상이나 사람의 생존 기록이 아니다.

## 정적 분석

`flutter analyze lib/renewal test/renewal/circus_handoff_test.dart --no-pub`: **No issues found**.
전체 `flutter analyze --no-pub`: **기존 구형 코드의 warning/info 42건**, error 없음. 지적된 `lib/components` 및 `lib/plate_game.dart`는 HEAD 대비 변경 없음.

## 유지 확인

`circus_model.dart`, `monkey_voice_gate.dart`, `sound_manager.dart`, 저장·순위표 구현 변경 없음.
감속 `.8`, 5개 그릇·하트 3개, 가속·과속·방어·공격·점수 규칙 변경 없음.
package id와 릴리스 서명 설정 변경 없음. 인트로·안내는 음성을 재생하지 않는다.

## 미확인 항목

`adb devices`에 연결 기기가 없었다. 따라서 Android 실기기 콜드 실행, 물리 뒤로가기, 안전영역, 8상태 전환의 연속 영상, 실제 휜 막대 양손 접점의 영상 검증은 **미실시**다.
소프트웨어 렌더링의 양방향 포즈 시트와 기존 접점 수치 테스트는 통과했지만 실기기 영상 검증을 대신하지 않는다.
원격 push는 하지 않았다.
