# SpinGo 보상형 이어하기 테스트

리뉴얼 버전 `1.2.8+16`에서 광고 동작만 확인할 때는 별도 설치용 프로필 APK를 쓴다. 순위표를 함께 확인할 때는 아래 내부 테스트용 AAB를 Play 스토어에서 설치한다. 두 방식 모두 Google 데모 광고만 사용한다.

## 갤럭시에서 확인하기

1. Android ARM64 기기에 테스트 APK를 설치하고 **SpinGo Test**를 실행한다. 기존 앱을 삭제하지 않아도 된다. 테스트 앱의 설정과 기록은 따로 저장된다.
2. 게임을 시작하고 하트 3개를 잃을 때까지 기다린다. 조작 없이 약 45초면 결과 화면이 열린다. 직접 플레이하는 동안에는 광고를 요청하지 않는다.
3. **광고 보고 이어하기**를 한 번 누른다. Google의 데모 광고가 표시되는지 확인한다. 광고 클릭이나 앱 설치는 필요 없다.
4. 시청을 마치고 닫으면 하트 1개가 채워진다. 광고를 보기 전의 점수와 시간, 사발과 쟁반 상태가 유지되는지 확인한다. **계속하기**를 눌러야 접시가 움직인다. 하트를 또 잃으면 이번 판의 광고 버튼은 사라진다.
5. **무료로 다시 시작**을 누르면 0점과 하트 3개로 새 판이 시작된다. 다음 판에는 보상을 다시 받을 수 있다.
6. 보상 전에 닫기, 인터넷 끊기, 광고 준비 중 무료 재시작, 빠른 두 번 탭도 확인한다. 광고가 지급을 확정하기 전에 닫으면 하트는 늘지 않는다. 로딩을 취소한 뒤 새 판 위로 광고가 뜨면 안 된다.
7. 화면 회전, 홈으로 나갔다가 복귀, 음소거, 광고 종료 뒤 배경음과 터치도 확인한다. 데모 광고가 보이지 않으면 기기 모델, Android 버전, 당시 화면과 재현 순서를 기록한다.

## 광고 초기화와 오류 확인

15번에서는 SDK 초기화 전에 게시자 퍼스트 파티 ID 설정을 호출해 첫 광고 요청이 실패할 수 있었다. 16번은 연령과 맞춤설정 제한을 먼저 적용하고, 초기화 완료 후 ID 사용 중지 설정이 저장된 경우에만 광고를 요청한다. 무료 재시작 또는 화면 종료로 취소한 이전 요청이 뒤늦게 광고를 띄우지 않아야 한다.

데모 광고 오류가 보이면 코드와 재현 순서를 기록한다. SDK의 원문 오류나 사용자 정보는 화면에 노출하지 않는다.

- `AD_INIT`, `AD_INIT_TIMEOUT`은 SDK 초기화 단계를 가리킨다.
- `AD_PRIVACY`는 ID 사용 중지 설정을 저장하지 못한 경우다.
- `AD_LOAD_숫자`, `AD_SHOW_숫자`는 각각 불러오기와 표시 단계의 SDK 오류 코드다.
- `AD_LOAD_TIMEOUT`은 광고 요청 후 18초가 지난 경우다. `AD_FOCUS`와 `AD_NOT_READY`는 앱이 광고를 표시할 상태인지 확인하는 단계다.

## 빌드 재현

Flutter 3.35.5, Dart 3.9.2, JDK 21, Android SDK 35·36, NDK 28.2.13676358과 CMake 3.22.1을 사용한다. 프로젝트에서 Gradle 8.13, AGP 8.13.2, Kotlin 2.3.0을 지정한다. 광고 SDK는 Android 네이티브 모듈에만 포함된다.

```sh
flutter pub get --enforce-lockfile
flutter analyze lib/main.dart lib/language_manager.dart lib/renewal test/renewal tool/audio_device_probe.dart tool/intro_character_probe.dart --no-pub
flutter test test/renewal --no-pub --concurrency=1 --dart-define=SPINGO_CAPTURE=true
flutter build apk --profile --target-platform android-arm64 --target lib/main.dart --no-pub
(cd android && ./gradlew :app:testProfileUnitTest --tests com.bamnamulab.spingo.RewardedContinueTest -Ptarget-platform=android-arm64)
```

- 프로필 APK는 `com.bamnamulab.spingo.adtest`, 디버그 APK는 `com.bamnamulab.spingo.debug`로 설치된다. 둘 다 테스트용 서명과 Google 데모 ID를 사용한다. 이 두 패키지에서는 Play Games가 비활성화된다.
- 보상은 Google이 직접 제공하는 광고의 보상 콜백을 받은 뒤 광고가 닫히면 지급한다. 외부 미디에이션은 설정하지 않았다. 수익, 결제, 영구 아이템이 발생하지 않는다.
- 광고 요청은 사용자가 선택한 시점에 시작한다. 화면을 떠나거나 무료 재시작을 누르면 진행 중인 요청을 폐기한다. 광고 로딩 실패와 시청 중단에는 보상을 지급하지 않는다. 한 번의 성공만 기회를 소모한다.

## Play 내부 테스트용 AAB

기존 업로드 키 설정을 유지하고 아래 명령을 실행한다. 실제로 올리기 전에 Play Console에서 사용하지 않은 버전 코드인지 확인한다.

```sh
flutter build appbundle --release --no-pub --target lib/main.dart --build-name=1.2.8 --build-number=16 --dart-define=SPINGO_INTERNAL_TEST=true
```

- 패키지는 `com.bamnamulab.spingo`, 앱 표시는 `SpinGo Internal`, 버전명은 `1.2.8-internal`이다. 사용자 Gradle 설정에 운영 광고 ID가 있어도 데모 광고를 사용한다. 데모 요청의 어린이 보호 처리는 스토어의 대상 연령 선언과 별개다.
- [전체 점수판 설정](CIRCUS_RENEWAL.md#android-전체-점수판)을 따른다. 점수 전송을 끄는 `SPINGO_TEST_RUN=true`는 이 빌드에 사용할 수 없다.
- 내부 테스트 전용 AAB를 프로덕션으로 승격하지 않는다. 출시 시 아래 항목을 확인하고 내부 테스트 옵션을 뺀 뒤 더 높은 버전 코드로 새 AAB를 빌드한다.

## 실제 출시 전에 확인할 항목

- Play Console에서 대상 연령, 어린이 포함 여부, 광고 포함, 광고 ID, 데이터 보안, 개인정보처리방침과 판매자 선언을 점검한다. 구버전에서 이어진 마이크 및 블루투스 권한도 최종 배포본에서 점검한다.
- AdMob에 기존 패키지 `com.bamnamulab.spingo`를 연결하고 보상형 광고 단위의 보상을 하트 1개로 맞춘다. 광고 설정, 적용 국가의 동의 메시지, 연령 처리 방침을 확정한다. 테스트 앱은 Google의 샘플 ID를 사용하며 운영 계정의 UMP 동의 절차를 검증하지 않는다.
- 운영 앱에서 UMP 상태를 갱신하고 필요한 경우 광고 요청 전 동의 양식을 표시한다. 광고 요청이 허용돼야 SDK를 초기화한다. UMP가 요구할 때 인트로에 개인정보 설정을 노출한다. 모든 요청은 광고 콘텐츠 등급 G와 개인 맞춤설정 해제를 적용한다.
- 운영 ID는 소스에 커밋하지 않는다. 사용자 홈의 Gradle 설정 파일에 `spingoAdMobAppId`(물결표가 있는 앱 ID), `spingoRewardedAdUnitId`(슬래시가 있는 광고 단위 ID), `spingoAdAudience`를 설정한다. 연령 설정은 광고 요청 전체에 적용하며 `child`는 어린이 보호 처리, `teen`은 청소년 보호 처리, `adult`는 연령 처리 미지정을 뜻한다. 연령 분류가 불확실하면 운영 빌드를 진행하지 않는다. 혼합 대상의 연령별 분기는 구현하지 않았다.
- 기존 업로드 키를 사용한다. 운영 빌드에서 실사용 광고 ID, 연령 설정, 게임즈 프로젝트 ID 또는 순위표 ID가 빠지거나 Google 예제 광고 ID, SPINGO_TEST_RUN=true가 남아 있으면 릴리스 사전 검사가 실패해야 한다. 버전 코드 사용 이력, 인증서, 패키지명, 16KB 정렬과 실제 기기 작동은 최종 AAB 기준으로 다시 확인한다.

[Google 보상형 광고](https://developers.google.com/admob/android/rewarded) · [동의 메시지](https://developers.google.com/admob/android/privacy) · [연령별 광고 설정](https://developers.google.com/admob/android/targeting) · [16KB 호환성 확인](https://developer.android.com/guide/practices/page-sizes)
