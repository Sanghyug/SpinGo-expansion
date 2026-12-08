# SpinGo · 꼬마 서커스

**막대를 흔들어 접시를 돌려라!**

따뜻한 만화풍 서커스에서 다섯 개의 접시를 돌리는 Flutter 게임입니다.
너무 빨리 돌리면 날아가고, 느려지면 떨어집니다. 시간이 흐르면 같은 자리의
접시가 사발·직사각형 쟁반으로 변합니다. 난입한 원숭이가 흔드는 막대를
0.7초간 눌러 방어하세요. 다른 손가락으로 다른 막대를 돌릴 수도 있습니다.

![5개 접시로 시작하는 실제 Flutter 화면](docs/circus-preview.png)

## 실행

Flutter 3.35.5 / Dart 3.9.2 기준입니다. 가로 화면에서 플레이합니다.

```sh
flutter pub get
flutter run -d chrome
```

기존 확장판은 `flutter run -d chrome -t lib/legacy_main.dart`로 실행할 수 있습니다.
Android 서명 파일은 로컬에서 보관하며 저장소에 포함하지 않습니다.

## 검증

```sh
flutter analyze lib/main.dart lib/renewal test/renewal
flutter test test/renewal
flutter build web --release --no-web-resources-cdn
```

리뉴얼 구현과 밸런스, 파일 구조, 보존 범위는 [개발 안내](docs/CIRCUS_RENEWAL.md)를 참고하세요.
