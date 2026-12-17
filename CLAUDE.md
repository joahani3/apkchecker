# apkchecker — 작업 규칙

## 릴리스 빌드 / 서명 키 규칙

**release(APK/AAB) 빌드는 반드시 `scripts/release-build.sh`로 한다.** 키값을 직접 환경변수·`local.properties`에 넣거나 `./gradlew assembleRelease`를 단독 실행하지 않는다.

- 키스토어(`*.jks`)와 `keystore.properties`는 평문으로 Git에 올리지 않는다. OpenSSL(`-aes-256-cbc -pbkdf2 -iter 200000 -salt`)로 암호화한 `keystore-enc/*.enc`만 커밋한다.
- 빌드 흐름: 비밀번호 입력 → `.enc` 복호화(원래 경로로 복원) → `keystore.properties`의 키값(`STORE_PASSWORD`/`KEY_PASSWORD`/`KEY_ALIAS`/`KEYSTORE_PATH`)을 Gradle에 전달 → 서명 빌드 → 성공/실패/중단과 무관하게 복호화한 평문 즉시 삭제.
- 사용: `scripts/release-build.sh [apk|aab|both]` (기본 both). 비밀번호는 사용자가 직접 입력한다. 대신 입력하거나 파일에 저장하지 않는다.
- 키 파일을 새로 만들거나 바꾸면 `scripts/keystore-encrypt.sh`로 다시 암호화해 `keystore-enc/`를 커밋한다. 임의의 가짜 키 파일은 만들지 않는다.
- 이미 평문이 존재하면 복호화를 건너뛰고 그 파일은 삭제하지 않는다. 강제 종료(kill -9)·정전 시 평문이 남을 수 있으니 확인한다.
- 버전(versionCode/versionName) 상향은 전역 규칙대로 빌드 전에 먼저 수행한다. 이 스크립트는 버전을 올리지 않는다.
