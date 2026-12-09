# SpinGo 후속 수정 — 원숭이 오디오·점프·저속 낙하 경고

작성일: 2026-12-09 KST
대상: C:\Users\parki\spingo_renewal / codex/spingo-circus-renewal
시작 HEAD: 3d6b5a3a3192cf1fabe319ab64ef5091dbd02505

## 범위와 보존 확인

요청한 세 항목만 변경했다. 승인된 중앙 조작 영역·막대 휨/고정 끝점·누름 색상·홀드/스와이프·사발 무늬는 그대로다. [코드 비교 기록](audio-monkey-danger-20261209/preserved-controls.json)은 기존 HEAD의 grip/polePoint/polePath, _poleShake/_drawPole, _bowlStripes, pointerDown~cancelTouches, 원숭이 방어 상태 처리, DishPhysics 블록이 동일함을 확인한다. 기존 입력 회귀 테스트도 통과했다. 미확인된 오른쪽 고유 입력 누락을 이번에 해결했다고 주장하지 않는다.

## A. 오디오 중단 원인·수정·실기기 검증

사용 라이브러리는 현재 lock 기준 audioplayers 6.5.1 / audioplayers_android 5.2.1 / platform_interface 7.1.1이다. 라이브러리를 업그레이드하지 않았다. 기존 BGM과 효과음은 서로 다른 AudioPlayer였지만 모두 AndroidAudioFocus.gain 기본값을 사용했다. 설치된 플러그인의 FocusManager는 AUDIOFOCUS_LOSS에서 기존 플레이어를 멈춘다. [공식 AudioContext API](https://pub.dev/documentation/audioplayers/latest/audioplayers/AudioContextAndroid-class.html)와 실제 설치 버전 소스도 대조했다.

첨부 영상의 녹음 36~56초 구간은 추출한 1초 RMS가 모두 0이었다. [분석 기록](audio-monkey-danger-20261209/reference-rms.json). 원본 영상 전체를 새로 복사하거나 변경하지 않았다.

같은 USB 실기기에서 수정 전 코드를 별도 시험 앱으로 재현했다. 원숭이 효과음 시작 후 BGM 네이티브 재생 위치가 1,992ms에서 멈췄으며, 효과음이 끝난 이후에도 19초 시점까지 같은 위치였다. Dart state는 playing이라 상태값만으로는 중단을 감지하지 못했다. [수정 전 소리 포함 영상](audio-monkey-danger-20261209/before-device.mp4), [기록](audio-monkey-danger-20261209/before-device.log).

수정 내용:
- BGM만 오디오 포커스를 요청한다. 원숭이와 일반/실패 효과음은 별도 플레이어에서 audioFocus.none으로 재생한다. 음악 볼륨을 낮추거나 효과음 때문에 음악을 재시작하지 않는다.
- 원숭이 완료/정리 함수의 BGM 강제 재시작을 제거했다. legacy named argument는 소스 호환을 위해 받지만 음악을 되살리는 역할은 없앴다. 실제 재생/중단은 공연 시작·실패·리스폰·일시정지 등의 기존 상태 경로가 담당한다.
- 원숭이 완료 구독을 취소·정리하고 세대 번호로 오래된 비동기 준비/완료를 무효화한다. 실패·일시정지·음소거와 겹쳐 준비 중이던 효과음이 뒤늦게 시작되지 않게 했다.
- 개발용 오디오 추적은 기본 off, 최대 256개 버퍼다. SPINGO_AUDIO_TRACE 또는 시험 도구에서 활성화하며 이유·상태·플레이어 ID·시각을 기록하고 native position을 별도 조회한다.

실기기 결과:
- SM_S948N / R3KL20AW9YF, scrcpy가 보고한 OS Android 17. 실제 장치 내부 출력 오디오를 녹화했다. 마이크 녹음이나 원음을 사후에 영상에 덧붙인 합성물이 아니다.
- 원숭이 효과음 3회가 모두 자연 완료했다. 첫 음악 구간의 native position 표본에서 정지/역행 0건, 효과음 시작·완료로 BGM stop/play 추가 발생 0건.
- 실제 녹음에서 BGM 원음과 원숭이 원음의 정규화 상관을 같은 겹침 구간에서 각각 확인했다. 3회 BGM 상관 약 0.59/0.59/0.67, 원숭이 약 0.70/0.73/0.73이다. 단순히 녹음이 무음이 아니거나 Dart playing인 사실만으로 동시 재생을 판정하지 않았다.
- 실제 사발 낙하로 하트가 3→2가 됐을 때만 BGM이 멈추고 crash 효과음이 재생됐다. 리스폰 후 BGM 1회 재생, 동일한 BGM 플레이어 ID 유지.
- 시험 중 BGM play는 시작·리스폰·일시정지 후 명시적 재개 총 3회, stop은 실패·일시정지·시험 종료 총 3회다. 원숭이 종료가 이를 추가하지 않았다.
- 효과음 중 수명주기 paused 콜백을 발생시켜 실제 게임 페이지의 일시정지 경로를 확인했다. 이후 명시적 시험 재개에서 음악 1회 재생했다. 음소거 중 원숭이는 정리되고 음악 position만 계속 진행했으며, 해제 후 같은 position에서 들리므로 트랙을 재시작하지 않았다.
- OS 홈 화면으로 실제 이동한 장시간 백그라운드·전화/외부 음악 앱 포커스 경쟁은 이번 실기기 시험 범위가 아니다. 위 수명주기 시험은 framework 콜백으로 발생시켰다. 유선/블루투스 출력별 청감까지 모두 검증한 것으로 보고하지 않는다.

[최종 USB 소리 포함 영상](audio-monkey-danger-20261209/usb-verification.mp4), [최종 앱 로그](audio-monkey-danger-20261209/after-device.log), [상관·RMS·상태 분석](audio-monkey-danger-20261209/audio-analysis.json).

## B. 두 번째 원숭이 행동

코드에서 두 번째 행동은 act>=3, monkey==backstage일 때의 뛰어다니기였다. 첫 번째 천천히 걷기, 경고·진입·공격·홀드 방어·떠나기 규칙은 바꾸지 않았다.

| 값 | 이전 | 수정 후 | 비율 |
|---|---:|---:|---:|
| 이동 위상 속도 | 2.9 rad/s | 2.32 rad/s | 80% |
| 한쪽 이동 소요 시간 | 약 1.0833초 | 약 1.3541초 | 1.25배 |
| 한 번 점프 주기 | π/13≈0.2417초 | π/10.4≈0.3021초 | 1.25배 |
| 수직 높이 | 24×stage.scale | 32.4×stage.scale | 1.35배 |

MonkeyRoam.clock에서 시간만 1/1.25로 바꿔 중복 감속을 피했다. sin 기반 착지/정점과 바닥 높이·이동 범위는 유지하며 화면 높이 기준 scale을 적용한다. 막대·공격 판정과 무관한 장식 행동이다. 같은 경과 시간에서 계산하므로 FPS에 따라 이동량을 누적하지 않는다. 실기기 영상에서 더 높아진 이동과 상단 UI/그릇을 가리지 않는 경로를 확인했다. 비교 수치는 실제 전후 코드 공식에서 계산하고 회귀 테스트로 확인한 값이다.

## C. 저속 낙하 붉은 경고

낙하 임계값 omega<=3과 감속은 변경하지 않았다. 회전이 저속으로 낙하하기까지의 로컬 추정값 `(omega-3)/(재질 friction×현재 frictionMultiplier)`에서 경고를 계산한다. 원숭이의 기존 가속/방어 바닥 속도로 저속 낙하하지 않는 상태는 제외한다. 이 예측은 현재 상태 기준이며 장래 스와이프나 방해까지 포함한 고정 생존 시간 보장은 아니다.

- 3초 미만에서 약한 경고를 시작하고 가까워질수록 강도를 올린다. warning target=.18+.82×(1-seconds/3).
- 진입은 exp(-12×dt), 회복 시 해제는 exp(-5×dt) 보간한다. 손을 댔다는 이유로 지우지 않고 실제 회전 회복 뒤 부드럽게 해제한다.
- 접시/사발/트레이 실루엣의 바깥에만 붉은 테두리·빛을 그린다. 얼굴·점선·사발 무늬는 기존 레이어로 위에 유지한다. 입력 성공 색상은 변경하거나 경고에 재사용하지 않았다.
- 색상은 #EE332E, 시각 세기는 sqrt(warning)로 변환해 초기 경고도 배경에 묻히지 않게 했다. 빠른 점멸은 추가하지 않았다. 정상 고속/과속 날아감에 저속 붉은 경고를 표시하지 않는다.
- 실패/리스폰/재시작은 warning을 0으로 정리하고 일시정지는 상태 갱신을 멈춘다.
- 세 재질의 자연 감속 시험에서 식별 기준 warning>=0.10은 낙하 2.9417초 전에 도달했다. 각 시험의 실제 낙하는 기존 그대로 약 4.0000초였다. [측정](audio-monkey-danger-20261209/danger-timing.json).
- 실기기에서 접시 경고→실제 가속 후 회복, 사발/트레이의 같은 긴급도 표시, 트레이 회복·사발 실제 낙하·리스폰 정리를 확인했다. [경고 장면](audio-monkey-danger-20261209/danger-contact.png).

## 테스트·산출물·설치

- `flutter test test/renewal --no-pub`: 54개 통과. 이번 요청과 무관한 기존 opt-in 캡처 시험 2개는 skip. [최종 결과](audio-monkey-danger-20261209/test-results.txt).
- `flutter analyze lib/renewal lib/sound_manager.dart test/renewal tool/audio_device_probe.dart --no-pub`: No issues found.
- 새 테스트는 효과음 3회 완료 시 BGM 호출 불변, 늦은 완료와 실패/리스폰, 준비 중 효과음 취소, paused/mute 중 BGM 재시작 방지, 그릇별 선행 경고·회복·pause/reset, 점프 비율을 검증한다. 모의 테스트와 실제 Android 녹음을 구분했다.
- 실기기 시험은 `tool/audio_device_probe.dart`의 명시적 fixture다. 일반 게임의 자연 발생을 오래 기다리지 않도록 상태·효과음 이벤트를 주고 다른 그릇만 유지했다. 실제 audioplayers/게임 페이지/렌더러를 사용한다. 일반 진입점 lib/main.dart에는 fixture가 연결되지 않는다.
- 최종 영상은 장치 화면을 최대1280·30fps 제한으로 캡처했고, 영상만 압축해 약54초로 정리했다. 오디오는 장치 출력 트랙을 유지했다. 초기 고해상도 재녹화 시작이 실패하여 해상도·컨테이너를 변경했고 최종 녹화/디코딩은 성공했다.
- 변경 파일: lib/sound_manager.dart, lib/renewal/circus_game.dart(오디오 상태 로그/취소), circus_model.dart(표시 전용 위험도), circus_painter.dart(점프/위험 표시). 새 테스트 2개와 tool의 기기 시험·분석 코드 및 이 보고서를 추가했다.
- 기존 미커밋 Android Gradle/debug manifest·플랫폼 생성 파일 변경·ZIP 삭제 상태·이전 APK는 보존하고 이번 커밋에서 제외한다. 접시 순서·점수·하트·물리·리스폰 규칙은 유지하며 Play 스토어 배포는 하지 않았다.
- 사용자 후속 요청에 따라 APK 파일 링크 제공 대신 USB 일반 앱을 업데이트하고 실행했다. `adb install -r`: Success, 실제 MainActivity 실행 Status ok. 기존 일반 앱 데이터는 삭제하지 않았다.
- 이번 작업에서 처음 설치한 임시 .test 앱은 firstInstallTime을 확인한 뒤 제거했다. 현재 휴대폰에 띄운 것은 일반 패키지 com.bamnamulab.spingo이다.
- 일반 앱: versionName 1.1.3 / versionCode 7. 빌드 경로 C:\Users\parki\spingo_renewal\build\app\outputs\flutter-apk\app-release.apk.
- APK SHA-256: FA4939B009F0D857D1F5A3619B308F5E42775CB6C0C7A5A9B31B40168926A98C.
- 서명 인증서 SHA-256: db189bf4298fe035bf6ddc9a01e3cbe658dbcf52c4d40064e09e679a1e7e5146. 기존 앱과 동일하다.
- 빌드: `flutter build apk --release --target=lib/main.dart --build-name=1.1.3 --build-number=7 --no-pub`.
