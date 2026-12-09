# SpinGo 통합 입력·막대 휨·사발 회전 검증

작성일: 2026-12-09 KST
작업 경로: C:\Users\parki\spingo_renewal
브랜치: codex/spingo-circus-renewal
시작 HEAD: 36cd33145b39323a5d8890559cdb7b69ae10df9b

## 수정 전 알고리즘과 재현 결과

- 입력은 `circus_game.dart`의 Listener → StageGeometry.hitTest → `circus_model.dart`의 pointerDown/pointerMove → omega/holdProgress → `circus_painter.dart`로 흐른다. 현재 리뉴얼 화면은 Flutter CustomPainter이며 Flame의 입력 인식기를 사용하지 않는다. 두 프레임워크가 같은 입력을 중복 처리하는 경로는 없다.
- 이전 시작 임계값은 누적 가로 변위 6게임단위였다. 반면 홀드 자격은 누적 가로 경로 12단위 이내로 따로 판정했다. 큰 수직 이동은 판정에서 빠졌다. 즉시 방어가 시작되고 0.7초 후 방어 성공하는 규칙이다.
- 기존 HEAD를 별도 테스트 fixture로 읽어 재현했다. 오른쪽 끝(id=4)에서 0.3초 홀드 후 10단위 이동: 스와이프 판정 이후에도 holdProgress가 0.4285714285714287로 유지됐다. 수정 후 동일 시험에서는 0이다. [수정 전 기록](integrated-input-20261209/before-hold-probe.json), [수정 후 기록](integrated-input-20261209/after-hold-probe.json).
- 같은 충돌은 모든 막대에서 발생할 수 있다. 오른쪽에만 있는 버그라고 보고하지 않는다.
- 제공 영상(2340×1080, 30fps, 56.8초)의 여러 시점을 추출해 확인했다. 영상은 막대와 그릇의 동반 이동 및 플레이 상황 참고 자료이며 원시 터치 기록이 없으므로 개별 입력 누락이나 OS 취소 원인을 확정할 자료는 아니다.

## 변경 후 입력 규칙

- `InputGesture.candidate / hold / swipe`를 포인터별로 관리한다. 페이지의 별도 포인터→막대 Map을 제거하여 모델이 대상을 단독 소유한다.
- 손떨림은 최초 누른 점 p0로부터의 2차원 유클리드 거리로 판정한다. 최종 시험값은 화면의 Flutter 논리픽셀 8.0이며 경계값 자체는 홀드 범위에 포함한다(`distance <= 8`). 6/10/12 후보를 실제 손가락으로 비교 튜닝한 결과라고 주장하지 않는다.
- 반경 안에서 3초 동안 작은 원을 반복해도 경로 길이를 누적해 스와이프로 바꾸지 않는다. 의도적이고 느린 이동도 p0에서 8을 초과하면 같은 접촉에서 스와이프로 전환한다. 방어 진행률과 홀드 시간을 즉시 0으로 만든다.
- 전환 이벤트는 p0 기준 순수 가로 변위를 한 번 반영한다. 홀드 동안의 왕복 경로를 재생하지 않는다. 이후는 각 가로 구간의 절댓값으로 가속하며 원점 복귀·반전·정지로 홀드에 돌아가지 않는다.
- 큰 수직 이동도 스와이프 상태로 전환하여 방어를 종료한다. 가속 축은 기존 좌우 규칙대로 가로 이동만 사용하므로 수직만 움직이면 가속 0이다.
- 조작 시작 영역은 기존 56×64논리픽셀을 유지했다. 중심은 실제 받침 접점(baseY-7×scale)과 위 지지점(topY)의 중점이다. 그림과 판정은 같은 grip 데이터를 사용한다. 포인터는 시작할 때만 선택하고 영역 밖 이동·이웃 통과에도 대상을 유지한다. 영역 밖/UI에서 시작한 접촉은 이동 중 채택하지 않는다.
- 기존 원숭이 공격 대상에 대한 스와이프 가속 금지는 보존했다. 공격 중 대상에서 움직이면 상태는 swipe로 전환되지만 가속은 `monkey target requires hold`로 명시적으로 거절한다. 방어 성공 후 leaving 상태에서는 손을 떼지 않고도 가속된다. 공격 중 재방어는 새 접촉이 필요하다. 이 정상 거절과 원시 이벤트 누락을 구분한다.
- up/cancel/일시정지/실패/재시작에서 포인터·홀드를 해제한다. 상태 취소 시 휨도 초기화하며 일반 release 후에는 짧게 감쇠한다. 그릇 변환은 같은 id와 객체를 유지한다.

## 오른쪽 끝 집중 점검

- 마지막 인덱스는 4이며 hitTest는 id<5를 순회한다. 오른쪽만의 clamp, 가속계수, 쿨다운 또는 별도 제스처 처리 경로는 없다.
- Listener의 localPosition은 SafeArea 내부 논리 좌표이며 DPR을 또 곱하지 않는다. 시작점과 현재점 모두 같은 좌표계다. 물리 입력 거리만 stage 높이/450으로 나눠 기존 가속 거리 단위로 바꾼다.
- 가운데(id=2)와 오른쪽(id=4)에 같은 입력을 넣어 빠른/느린/홀드 후/안쪽 경계 시작, 좌우 및 원점 복귀를 비교했다. 3개 뷰포트·안전여백 조건에서 48개 제스처 모두 선택 1회·전환 1회이며 대상 오류 0이다. [요약](integrated-input-20261209/right-center-summary.json)과 인접한 전체 JSON에 원시 수신, 선택, 전환, 적용, up/cancel을 보존했다.
- 시험 조건: 844×390 DPR1, 약 891.43×411.43 DPR2.625에서 왼쪽 39.6 또는 오른쪽 39.6논리픽셀 여백. 이는 실제 기기 크기를 근사한 자동 시험이며 실기기 측정값으로 단정하지 않는다.
- 기존 별도 반복 시험에서도 세 화면 크기 각각 5개 막대×좌우 10회=100회, 합계 300회에서 대상·중복·예상 가속량 오류 0이었다. 비교 시험 48개와 합쳐 시험했다.
- pause 버튼/팝업과 바깥 시작에서 막대 선택이 발생하지 않고, 닫은 뒤 다음 입력이 정상 반영된다. 중앙 영역이 무대 안에 있고 버튼에 가리지 않는지 widget hit testing으로 확인했다.
- 오른쪽 고유의 간헐적 누락은 자동 시험에서 재현되지 않았다. OS 가장자리 제스처에 의한 원시 이벤트 미수신/취소와 실제 손가락 시작점이 영역 밖인 사례는 이번 기록으로 확정하지 못했다. 전체 해결로 단정하지 않는다.

## 막대와 그릇 렌더링

- 기존 끝점 이동과 그릇에 공유되던 _poleShake 오프셋을 분리했다. StageGeometry.polePoint/polePath는 d(t)=A×16t²(1-t)²를 사용한다. 양 끝 위치와 수평 기울기는 0, 중앙만 A만큼 변한다. 32구간으로 매끄럽게 그린다.
- 유효한 양의 가속 이벤트에서만 방향성 휨을 만들며 2~6논리픽셀로 제한한다. exp(-20×dt) 감쇠로 약 150ms에 95% 복귀한다. 나무 외곽선·색과 하단 받침은 유지했다.
- 정상 지지 상태의 그릇 위치는 g.x/topY이며 휨을 상속하지 않는다. 접시·사발·트레이 모두 고정 지지점과 기존 underside 회전 보정을 유지한다. 기존 위험 기울기, 추락/날아감은 유지했다. 원숭이 장식 흔들림도 중앙 휨으로 제한되어 끝점을 끌지 않는다.
- 사발 외벽은 기존 body Path로 clip하고, 앞쪽 반구(cos>0)의 서로 다른 간격 5개 세로 무늬만 곡면 투영한다. 가장자리로 갈수록 폭이 줄고 뒷면은 그리지 않는다. 얼굴은 별도 기존 레이어로 유지한다.
- 실제 omega는 rad/s이며 기존 접시 점선·트레이는 angle += omega×dt를 계속 사용한다. 사발의 별도 surfaceAngle은 omega×0.25×dt로 적분한다. 30fps에서 반복 무늬의 역회전 착시를 줄이기 위한 일정한 표시 계수이며 실제 가속/물리 수치는 바꾸지 않는다. 속도가 높을수록 표시도 빨라지고 0·pause·recovering에서는 위상이 멈춘다.

## 진단과 검증 결과

- 기본 릴리스 APK는 진단 비활성화. `--dart-define=SPINGO_INPUT_TRACE=true`로 켜면 정확한 시작 영역, p0 반경, 포인터 경로/제스처 상태를 표시한다.
- 최대 256개 버퍼에 벽시계·모델 시간·원시 이벤트 타임스탬프·화면/로컬/게임 좌표, 대상, p0 변위·반경, 전환/거절/취소, 방어 상태, 가속 전후·실제/표시 위상·휨을 기록한다. 상위 Listener로 UI가 받은 원시 이벤트도 구분하며 모델은 stage 입력만 처리한다. 진단 빌드에서는 원시 move 매번 대신 선택/상태전환/적용/거절/up/cancel을 adb logcat의 SpinGoInput으로 출력한다.
- flutter test test/renewal --no-pub: 44개 통과, opt-in 영상 시험 2개는 일반 실행에서 skip. [최종 결과](integrated-input-20261209/test-results.txt).
- flutter analyze lib/renewal test/renewal --no-pub: No issues found. 전체 레거시 분석의 기존 경고는 전 작업 보고서에 기록돼 있으며 이번 변경에 섞어 수정하지 않았다.
- 경계 7.999/8/8.001, 3초 손떨림, 느린 이동, 홀드→스와이프, 수직 이탈, 왕복, 두 손가락 독립, 취소/재개/실패 복구/변환, 끝점 불변, 위상·pause·0속도 정지 회귀 시험을 포함한다.
- [30fps 영상](integrated-input-20261209/verification-30fps.mp4), [60fps 영상](integrated-input-20261209/verification-60fps.mp4), [검토용 화면](integrated-input-20261209/verification-contact.png)은 실제 위젯/렌더러를 구동한 자동 시험이다. 스마트폰 촬영으로 보고하지 않는다. 30fps 영상은 홀드 손떨림→동일 포인터 스와이프와 오른쪽 양방향·중앙 휨, 두 영상은 사발 감속→입력 재가속→정지 상태를 보여준다. 일반 게임 대기 없이 상태를 설정하는 test fixture이며 관련 없는 네 그릇 속도만 시험에서 유지했다.
- 영상 재생성: `flutter test test/renewal/circus_capture_test.dart --dart-define=SPINGO_CAPTURE=true --no-pub` 후 OpenCV가 설치된 Python으로 `py tool/encode_input_verification.py` 실행.

## 실기기·APK·보존 범위

- USB 기기 R3KL20AW9YF / SM_S948N 인식. adb install -r 결과 Success, 데이터 삭제 없이 업데이트했다. 이전에 사용자가 직접 테스트를 선택했으므로 이번에는 자동 휴대폰 조작·녹화를 하지 않았다. 실기기 손떨림/오른쪽 누락 재시험은 사용자 직접 시험 대기이며 자동 시험과 구분한다.
- APK: C:\Users\parki\spingo_renewal\spingo-renewal-1.1.2-6-integrated-input-release.apk
- package com.bamnamulab.spingo / versionName 1.1.2 / versionCode 6.
- SHA-256: 175E8616E0EDB5DF76EFEEAD9FBA9B17221F54EDD33439ADB61DEEBED6835AE3
- 서명 인증서 SHA-256: db189bf4298fe035bf6ddc9a01e3cbe658dbcf52c4d40064e09e679a1e7e5146. 이전 설치본 및 이전 APK와 동일하다.
- 재현 빌드: flutter build apk --release --build-name=1.1.2 --build-number=6 --no-pub.
- 작업 전 Android Gradle/debug manifest 수정, 플랫폼 생성 파일 변경, ZIP 삭제 상태, 이전 APK는 보존하고 이번 커밋에 포함하지 않았다. 물리 상수·점수·진행 순서·감속·과속/저속 실패·하트·원숭이 규칙은 유지했다. 바뀐 부분은 입력 상태/유효 조건과 장식 렌더링이다. Play 스토어 배포는 하지 않았다.

## 최종 산출물 확인

- 영상 시험 2개 모두 통과했고 마지막 정적 분석도 문제 0건이다. 인코딩 결과 30fps 영상 390프레임/13초, 60fps 영상 390프레임/6.5초이며 다시 디코딩하여 프레임 수와 fps를 확인했다.
- 30fps 사발 구간은 omega 약 12→8로 자연 감속한 뒤 실제 입력으로 약 26까지 재가속하고 다시 감속한다. 정상 구간의 모든 캡처는 playing 상태이며 pause 구간의 surfaceAngle은 동일하다. 60fps에서도 정상 구간의 playing 상태와 pause 위상 고정을 확인했다.
- 검토용 여러 프레임에서 중앙 휨, 위 접점의 그릇 비이동, 사발 외벽 클리핑 및 얼굴 가독성을 확인했다. 실기기 고주사율의 지각적 손맛/역회전 착시까지 확인한 것은 아니다.
- 실제 수정 파일: lib/renewal/circus_game.dart, circus_model.dart, circus_painter.dart; 기존 테스트 갱신: test/renewal/circus_model_test.dart; 신규 테스트: circus_input_regression_test.dart, circus_capture_test.dart. tool/encode_input_verification.py와 이 보고서 및 integrated-input-20261209 아래 기록/영상은 검증 산출물이다.
