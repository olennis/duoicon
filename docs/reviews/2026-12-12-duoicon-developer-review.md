# DuoIcon 개발자 리뷰 (2026-12-12)

- 대상: `main` @ `9f33f38` (fix: show a full battery as charged while macOS finishes charging)
- 리뷰 범위: `Sources/DuoIcon/*.swift`(7개, 약 2,560줄), `Package.swift`, `Info.plist`, `build-app.sh`, `build-icons.sh`, `scripts/check-localization.py`, README/CHANGELOG
- 리뷰 방식: 코드 정독 + 실행 중인 프로세스 읽기 전용 관측(`top`, `sample`, `codesign -dv`, `security find-identity`, `log show`(TCC))
- 이 파일 외에는 아무것도 수정하지 않았음

## 0. 작업 전 상태 기록

- `git status --porcelain -uall` 결과: **출력 없음(미커밋 변경 없음, 추적되지 않는 파일 없음)**. `.build/`, `dist/`는 `.gitignore` 대상이라 표시되지 않는다.
- 현재 Mac: macOS 26.5.2 (25F84), Swift 6.3.3, Xcode 사용(`xcode-select -p` = `/Applications/Xcode.app/...`).
- **셀프테스트·로컬라이제이션 검사는 실행하지 않았다.** `swift run DuoIcon --self-test`는 `/tmp/duoicon-*.png`(`main.swift:925-940`, `main.swift:1013`)를 쓰고 `swift build`는 `.build/`를 갱신하는데, 이번 리뷰는 "쓸 수 있는 파일은 이 리뷰 파일 하나"라는 규칙을 따랐다. 테스트 항목은 코드를 읽고 평가했다.

## 1. 요약

| # | 항목 | 심각도 | 영향 | 노력 | 추천 |
|---|---|---|---|---|---|
| P1 | 0.5초마다 Wi-Fi `ssid()`를 동기 호출해 메인 스레드가 막힘 | **높음** | 배터리·반응성 | S | 추천 |
| P2 | 입력이 같아도 0.5초마다 아이콘을 다시 그림 | 중간 | 배터리 | S | 추천 |
| P3 | 슬라이더를 드래그할 때마다 전체 상태를 다시 읽음(Wi-Fi 포함) | 중간 | 드래그 끊김 | S | 추천 |
| P4 | 폴링을 이벤트 기반으로 바꾸기(CoreAudio/IOPS/CoreWLAN 리스너) | 낮음 | 배터리 | M | 선택(보류 가능) |
| T1 | ad-hoc 서명이라 재빌드할 때마다 손쉬운 사용 권한이 끊김 | **높음** | 핵심 기능(HUD) 상실 | S | 추천(동훈 결정) |
| T2 | 앱 사본이 두 개이고 실제 실행 중인 것은 `dist/` 사본 | 중간 | 권한 혼선 | S | 추천 |
| T3 | 위치 권한도 재빌드 후 다시 물을 수 있음(미검증) | 낮음 | SSID 표시 | – | 참고 |
| S1 | `VolumeKeyMonitor`: 탭이 한 번 만들어지면 다시 만들지 않음, `onActiveChange` 미사용 | 낮음 | 엣지 케이스 | S | 추천(정리) |
| S2 | `main.swift`가 1,020줄(컨트롤러·리더·렌더러·셀프테스트 혼재) | 낮음 | 유지보수 | M | 선택 |
| S3 | 구식 API(`lockFocus`, `activate(ignoringOtherApps:)`) | 낮음 | 경고/향후 | S | 선택 |
| B1 | `build-app.sh`가 이전 `dist/`를 지우지 않음, 서명 ID 고정 | 중간 | 재현성 | S | 추천 |
| B2 | 설치(`/Applications` 복사) 단계가 없음 | 중간 | T2의 원인 | S | 동훈 결정 |
| B3 | `check-localization.py`에 다른 프로젝트(`Unmouse`) 분기가 남아 있음 | 낮음 | 가독성 | S | 추천 |
| X1 | 셀프테스트가 앱 바이너리 안에 있고 첫 실패에서 바로 중단 | 낮음 | 디버깅 | S~M | 선택 |
| X2 | 볼륨 키 디코딩과 네트워크 정렬은 테스트되지 않음 | 낮음 | 회귀 위험 | S | 추천 |
| C1 | macOS 13~15 실기 검증이 없음(컴파일러 가용성 검사만) | 낮음 | 개인용이라 영향 적음 | – | 비추천(현 상태 유지) |
| D1 | README 구조/기능 설명이 코드와 다름 | 낮음 | 문서 | S | 추천 |

---

## 2. 성능·에너지 (폴링/타이머)

### 실측 (2026-12-12 약 22:15, 실행 중 PID 64101)

- `top -l 4 -s 2`: **CPU 1.1% 유지, POWER 1.1~1.2**, 메모리 22 MB. 메뉴바 아이콘 앱으로는 높은 편이다(대기 상태 메뉴바 앱은 보통 0.0~0.1%).
- `sample 64101 3`(약 3초, 메인 스레드 2,509 샘플):
  - 0.5초 타이머 경로(`main.swift:60` → `updateStatusIcon`): **169 샘플**
  - 그중 `WiFiReader.readStatus()`가 **145 샘플**이고, 대부분인 **117 샘플이 `interface.ssid()` 한 줄**(`main.swift:609`)이다. `rssiValue`/`interfaceMode`/`powerOn`(`main.swift:598-606`)이 나머지를 차지한다.
  - 실제 아이콘 그리기(`StatusIcon.make`)는 13 샘플에 그친다.
  - 즉 메인 스레드 시간의 약 5%가 Wi-Fi XPC 응답을 기다리는 데 쓰인다. CPU 점유보다 메인 스레드 블로킹과 `airportd`/위치 데몬 쪽 부하가 문제다.

### P1. Wi-Fi SSID 동기 조회 (심각도 높음 · 노력 S · 추천)

- 근거: `main.swift:59-64` 0.5초 반복 타이머 → `main.swift:196` `wifi.status()` → `main.swift:609` `interface.ssid()`.
- 메뉴바 아이콘 자체는 SSID를 쓰지 않는다. 연결 여부와 막대 수만 쓴다(`main.swift:406-408`). SSID가 필요한 곳은 패널 제목과 툴팁(`main.swift:610`, `main.swift:246-248`)뿐이다.
- 개선안: SSID는 캐시하고 (a) 패널을 열 때, (b) 연결 상태가 바뀔 때, (c) 그 밖에는 10~30초에 한 번만 다시 읽는다. `rssiValue()`/`interfaceMode()`는 지금처럼 유지해도 된다.
- 기대 효과: 측정 기준으로 타이머 비용이 약 70% 줄어든다(117/169).

### P2. 같은 입력이어도 매번 다시 그림 (중간 · S · 추천)

- 근거: `main.swift:209-221`. 매 틱마다 `NSImage`를 새로 만들고, 심볼 틴팅용 이미지를 한 장 더 만든 뒤(`main.swift:529`, `main.swift:564-574`) `button.image`를 다시 설정한다.
- 개선안: `(battery %, 충전/전원, wifi 연결·bars, volume dot 수, mute, center, appearance)`를 `Equatable` 키로 묶고, 키가 같고 전환 애니메이션 중이 아니면 렌더링을 건너뛴다. `model.apply`는 이미 같은 값이면 건너뛴다(`PanelModel.swift:84`). 아이콘에도 같은 방식을 적용하면 된다.

### P3. 슬라이더 드래그마다 전체 상태를 다시 읽음 (중간 · S · 추천)

- 근거: `PanelView.swift:580-585` `onChanged` → `onChange(fraction)` → `model.onVolume` → `main.swift:271-276` `setVolume` → `updateStatusIcon()`. 드래그 이벤트가 올 때마다 P1의 `ssid()`와 배터리 조회까지 함께 실행된다.
- 개선안: 볼륨 경로에서는 오디오 값과 아이콘만 갱신하는 가벼운 갱신 함수를 따로 쓴다. P1을 하면 이 문제는 대부분 사라진다.

### P4. 이벤트 기반 전환 (낮음 · M · 선택)

- `AudioObjectAddPropertyListenerBlock`(볼륨/뮤트/기본 출력 장치), `IOPSNotificationCreateRunLoopSource`(배터리), `CWEventDelegate`(SSID/링크) 리스너로 바꾸면 0.5초 폴링 없이 즉시 반영된다.
- 다만 개인용 앱에서는 P1+P2만으로 비용 대부분이 사라지므로 **과잉 엔지니어링에 가깝다**. P1/P2 적용 후에도 CPU가 0.3%를 넘을 때만 검토하라.
- 참고: 섬 타이머(`StatusPanel.swift:214`, 0.25초)와 전환 애니메이션 타이머(`main.swift:223`, 60 Hz)는 표시 중일 때만 돌고 끝나면 해제된다. 문제없다.

---

## 3. 권한(TCC)과 서명 안정성

### T1. ad-hoc 서명 → 재빌드마다 손쉬운 사용 권한 소실 (높음 · S · 추천, 방식은 동훈 결정)

**원인(실측으로 확인)**

- `build-app.sh:19` `codesign --force --sign - "$APP"` → ad-hoc 서명.
- `/Applications/DuoIcon.app`과 `dist/DuoIcon.app` 모두 `Signature=adhoc`, `TeamIdentifier=not set`이다.
- 지정 요구사항(DR)은 `designated => cdhash H"3b778af0…"`이다. TCC는 이 DR을 저장하므로, **바이너리가 1바이트만 바뀌어도 cdhash가 달라져 기존 허용 항목이 맞지 않는다.**
- TCC 로그가 오늘 밤 상황을 그대로 보여준다.
  - 21:43:58~59 `Failed to match existing code requirement for subject io.github.olennis.duoicon and service kTCCServiceAccessibility` (목록에는 켜져 있지만 실제로는 거부되는 상태)
  - 21:46:31 `type=Delete` (목록에서 제거)
  - 21:46:41 `type=Modify` (다시 추가)
  - 이후 22:12까지 DuoIcon에 대한 `Failed to match`는 **0건**이다.
- 결론: **재추가 이후 권한은 적용된 것으로 보인다(정황 증거).** 앱은 0.5초마다 `AXIsProcessTrusted()`를 다시 확인해 탭을 만든다(`main.swift:194` → `VolumeKeyMonitor.swift:13-18`). 그래서 재시작하지 않아도 반영됐을 가능성이 높다. 최종 확인은 볼륨 키를 눌러 아이콘 아래 섬 HUD가 뜨는지로 하면 된다.

**실제 Mac 인증서 조사 결과** (`security find-identity -v -p codesigning`)

- 유효한 코드 서명 ID **1개**: `Apple Development: <개인 Apple ID> (<ID 마스킹>)`
  - 유효기간: 2026-05-26 ~ **2027-05-26**
  - 공개 레포에 올라갈 수 있는 문서라 이메일과 팀/인증서 ID는 가렸다. 로컬에서 위 명령으로 확인할 수 있다.
- `Developer ID Application` 인증서는 **없다** → 공증(notarization)을 거친 외부 배포는 지금 불가능하다.

**해결책 비교**

| 방법 | 재빌드 후 권한 유지 | 비용/위험 | 평가 |
|---|---|---|---|
| A. 기존 **Apple Development** 인증서로 서명 | 유지(DR이 `identifier + Apple 발급 인증서` 기준이라 cdhash와 무관) | 인증서가 이미 있음. 첫 서명 때 키체인 접근 허용 팝업 1회. 2027-05 갱신 시 한 번 더 재부여가 필요할 수 있음 | **추천** |
| B. 키체인에서 자체 서명 인증서 생성 | 유지 | 인증서를 새로 만들어 신뢰 설정을 해야 함(A가 있으니 불필요) | 비추천 |
| C. ad-hoc 유지 + 재빌드마다 제거/재추가 | 매번 소실 | 지금 방식. `tccutil reset Accessibility io.github.olennis.duoicon` 후 재허용하면 조금 덜 번거로움 | 차선 |
| D. Developer ID + 공증 | 유지 + 타인 배포 가능 | 유료 Apple Developer Program 필요 | 배포할 때만 |

**A안 구현 메모(조사 결과일 뿐, 이번 리뷰에서 적용하지 않음)**

- `build-app.sh:19`를 `codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"`로 바꾸면, 기본값은 지금과 같은 ad-hoc이고 `SIGN_IDENTITY="Apple Development"` 환경변수를 줄 때만 인증서로 서명한다. 인증서 이름을 레포에 하드코딩할 필요가 없다.
- `--options runtime`(Hardened Runtime)은 **넣지 않는 편이 낫다**. 넣으면 위치 권한에 `com.apple.security.personal-information.location` 엔타이틀먼트가 필요해져 SSID 표시가 깨질 수 있다. 로컬 실행에는 필요 없다.
- 이 앱은 샌드박스 엔타이틀먼트를 쓰지 않으므로 프로비저닝 프로파일도 필요 없다.
- 전환 직후 한 번은 기존 ad-hoc(cdhash) 항목을 제거하고 다시 허용해야 한다. 그다음부터는 재빌드해도 유지된다.
- 확인 방법: `codesign -d -r- /Applications/DuoIcon.app`의 출력이 `cdhash H"…"`가 아니라 `identifier "io.github.olennis.duoicon" and anchor apple generic and certificate leaf[...]` 형태여야 한다.

### T2. 앱 사본 두 개, 실행 중인 것은 `dist/` (중간 · S · 추천)

- `lsappinfo`에 따르면 실행 중인 PID 64101의 `LSBundlePath`는 **`…/duoicon/dist/DuoIcon.app`**이다. `/Applications/DuoIcon.app`은 실행 중이 아니다.
- TCC 로그의 `binary_path`도 `dist/` 사본이다.
- 두 사본의 cdhash가 지금은 같아서(`cmp` 결과 바이너리 동일) 어느 쪽을 실행해도 같은 권한이 적용된다. 하지만 다음에 `build-app.sh`만 실행하면 `dist/` 사본만 바뀌어 두 사본의 서명이 갈라진다. 그러면 "어느 앱에 권한을 줬는지"가 다시 꼬인다.
- 권장: 평소에는 `/Applications` 사본만 실행하고, `dist/`는 빌드 결과물로만 쓴다. B2와 연결된다.

### T3. 위치 권한도 서명에 묶일 수 있음 (낮음 · 참고, 미검증)

- 위치 권한은 `main.swift:180-191`에서 요청하고 `Info.plist:17-18`에 설명 문자열이 있다. locationd도 클라이언트를 코드 서명으로 식별하므로, ad-hoc 재빌드 후 다시 묻거나 SSID 대신 "연결됨"만 보일 수 있다. 이번에는 실제로 확인하지 않았다. T1의 A안을 적용하면 함께 안정된다.

---

## 4. 코드 구조·안정성

### S1. `VolumeKeyMonitor` 수명 처리 (낮음 · S · 추천)

- `VolumeKeyMonitor.swift:13` `guard tap == nil`: 탭이 한 번 만들어지면 권한이 철회되거나 탭이 무효화돼도 다시 만들지 않는다. `isActive`(`:10`)는 `tapIsEnabled`로 상태를 반영하지만 복구 경로는 없다. 개인용이라 앱을 재시작하면 해결되므로 영향은 작다.
- `onActiveChange`(`:6`, `:15`, `:52`, `:58`)는 정의만 있고 어디서도 설정하지 않는다(grep 결과 대입 0건). 지우거나 실제로 연결하라.
- 탭 콜백(`main.swift:31-53`)에서 CoreAudio 동기 호출이 여러 번 일어난다(`defaultOutputDevice()`가 호출마다 다시 조회됨, `main.swift:765-775`). 다만 아이콘 갱신을 `async`로 미룬 판단(`main.swift:46-51`)은 좋다. 탭 타임아웃 시 재활성화(`VolumeKeyMonitor.swift:23-27`)도 잘 처리돼 있다.

### S2. `main.swift` 비대 (낮음 · M · 선택)

- `main.swift` 1,020줄에 `AppController`, `CenterTransition`/`CenterNotice`, `StatusIcon` 렌더러, `WiFiReader`/`BatteryReader`/`VolumeController`, 파비콘 빌더(`:808-835`), 셀프테스트(`:836-1017`, 약 180줄)가 섞여 있다.
- 최소안: 셀프테스트와 `StatusIcon`만 별도 파일로 옮긴다. 이때 `private` 타입 일부를 `internal`로 바꿔야 한다. 기능 변화가 없어 급하지 않다.

### S3. 구식 API (낮음 · S · 선택)

- `main.swift:188` `NSApp.activate(ignoringOtherApps:)`: macOS 14부터는 `NSApp.activate()`를 권장한다.
- `main.swift:390`, `main.swift:566` `NSImage.lockFocus()`: 호출 시점 화면 배율로 고정 렌더링된다. `NSImage(size:flipped:drawingHandler:)`를 쓰면 외장 모니터 배율이 달라도 선명하게 그려지고 P2 캐싱과도 잘 맞는다.

### 기타 확인 사항(문제 없음 또는 의도된 설계)

- Wi-Fi 스캔/접속은 전용 큐에서 실행하고 결과는 메인에서 처리하며, `found`는 큐에서만 접근한다(`WiFiNetworks.swift:16-32`). 정상이다.
- `networksetup`의 종료 코드를 믿지 않고 실제 SSID를 최대 5초 확인하는 방식(`WiFiNetworks.swift:89-94`)은 합리적이다.
- 저전력 모드 전환은 매번 관리자 암호를 요구한다(`WiFiNetworks.swift:111-119`). 인자가 Bool이라 셸 인젝션 위험은 없다. 종료 코드를 무시하지만, 다음 스냅샷에서 실제 상태로 돌아오므로 문제없다. 권한 헬퍼(SMJobBless 등)를 두는 것은 **과잉**이다.
- 충전 판정 수정(`main.swift:672-693`)과 셀프테스트(`:848-849`)가 일치한다.
- 드래그 중 타이머 값 무시(`PanelModel.swift:74-77`), 같은 값이면 다시 그리지 않음(`:84`)은 좋은 설계이고 테스트로도 보호된다.

---

## 5. 테스트 커버리지

### 현황

- `--self-test`(`main.swift:836-1017`): 볼륨 점 경계, 배터리 색, 충전 판정, 패널 위치(화면 가장자리 포함), 패널 상태, 스피커 심볼, SwiftUI 렌더링(PNG), 중앙 전환/Reduce Motion, Wi-Fi 막대/히스테리시스/안정화, 알림 우선순위(AirPods 포함), SF Symbol 존재, 아이콘 시트. 마지막 출력은 12개 범주다(`:1014`).
- `check-localization.py`: en/ko 키 일치, 플레이스홀더 일치, 소스의 `L10n` 리터럴 누락, 언어 선택 6가지 × (CLI, 재배치 앱) = 12가지 경우.
- XCTest 타깃과 CI(`.github/`)는 없다.

### X1. 셀프테스트 형태 (낮음 · S~M · 선택)

- `precondition`은 첫 실패에서 바로 중단되고, 대부분 메시지가 없어 어느 줄인지 크래시 로그로 찾아야 한다. 핵심 단언에 메시지 문자열을 붙이면 충분하다(S).
- XCTest로 옮기는 것(M)은 개인용 앱에서는 **비추천**에 가깝다. 지금 방식은 의존성 없이 잘 돌아간다.

### X2. 테스트 공백 (낮음 · S · 추천)

- 볼륨 키 `data1` 디코딩(`VolumeKeyMonitor.swift:30-48`, 코드 0/1/7, 상태 0x0a/0x0b, Option/Option+Shift 분기): 순수 함수로 빼면 몇 줄로 테스트할 수 있다. 회귀가 나면 HUD 전체가 망가지는 부분이라 가치가 있다.
- `WiFiNetworkService.order`(`WiFiNetworks.swift:98-103`): 이미 `static`이라 바로 테스트할 수 있다.
- `BatteryReader.status()`가 `percentage: -1`일 때 아이콘 시트에는 포함되지만(`main.swift:1002`), 패널 표시 문자열은 단언하지 않는다. 우선순위는 낮다.

---

## 6. 빌드/배포 스크립트

### B1. `build-app.sh` 재현성 (중간 · S · 추천)

- `build-app.sh:6-18`: 기존 `dist/DuoIcon.app`을 지우지 않고 그 위에 복사한다. 리소스를 지우거나 이름을 바꿔도 이전 파일이 번들에 남는다. 서명 전에 `rm -rf "$APP"`를 넣으면 해결된다.
- `build-app.sh:19`: 서명 ID가 `-`로 고정돼 있다. T1의 `SIGN_IDENTITY` 환경변수 방식을 쓰면 기본 동작은 그대로 두고 선택지만 늘어난다.
- `build-app.sh:5` → `build-icons.sh:4-5`: 빌드할 때마다 추적 파일 `Assets/favicon.png`/`.ico`를 다시 만든다. 지금은 결과가 결정적이라(`git status` 깨끗함) 문제가 없지만, macOS/`sips`가 업데이트되면 빌드만 해도 git diff가 생길 수 있다. 낮음.
- `Info.plist:11-12` 버전이 `1.0.0`/`1`로 고정돼 있다. 개인용이라 문제는 없지만, 사본이 여러 개일 때 어느 빌드인지 구분할 수 없다. 낮음.

### B2. 설치 단계 부재 (중간 · S · 동훈 결정)

- README(`README.md:75-80`)는 `open "dist/DuoIcon.app"`까지만 안내한다. `/Applications`로 바꾸는 작업은 수동이고, 그 결과가 T2(두 사본, `dist/` 실행)다.
- 선택지: `install-app.sh`(기존 앱 종료 → `/Applications` 교체 → 재실행) 추가, 또는 README에 수동 절차만 명시. 동훈 결정 항목으로 분리했다.

### B3. `check-localization.py` 잔재 (낮음 · S · 추천)

- `scripts/check-localization.py:10`, `:52-56`, `:76`에 `"Unmouse"` 분기가 있다. 다른 프로젝트에서 복사한 흔적이라 DuoIcon에서는 실행되지 않는 코드다. 지우면 스크립트가 약 10줄 줄어든다.
- 같은 스크립트가 `.build`를 `**/release/*build/...`로 glob한다(`:34`). 릴리스 빌드가 없으면 명확한 메시지로 실패하므로 괜찮다.

---

## 7. macOS 버전 호환

### C1. (낮음 · 비추천: 현 상태 유지)

- `Package.swift:9` `.macOS(.v13)`, `Info.plist:13` `LSMinimumSystemVersion 13.0`. 컴파일러가 가용성을 검사하므로 13 미만 API는 빌드 단계에서 걸러진다.
  - `onGeometryChange`(`PanelView.swift:46`), `ImageRenderer`(`main.swift:899`), 가변값 SF Symbol(`main.swift:518`)이 모두 통과해 빌드가 성공했다.
  - macOS 14 전용인 `.numericText`는 `#available`로 분기돼 있다(`PanelView.swift:777-781`).
- 실기 검증은 macOS 26.5에서만 했다. 13~15에서 머티리얼, 스프링, CoreWLAN 위치 권한 동작은 확인되지 않았다. 개인용(현재 26.5)이므로 따로 검증할 필요는 없다. 공개 배포를 결정하면 그때 재검토하라.
- macOS 14.4 이상에서 SSID를 읽으려면 위치 권한이 필요하다. 코드는 이를 반영해 처리한다(`main.swift:602`, `WiFiNetworks.swift:49`).

---

## 8. 문서

### D1. README 정합성 (낮음 · S · 추천)

- 프로젝트 구조(`README.md:128-143`)에 `WiFiNetworks.swift`와 `scripts/check-localization.py`가 빠져 있다.
- 상태 표(`README.md:23-32`)에 AirPods 출력 중 중앙 `airpods` 심볼(`main.swift:365-367`, `main.swift:415-416`)이 없다.
- 권한 재부여 안내(`README.md:65`)는 "다시 허용해야 할 수 있다"에서 끝난다. 실제로 필요한 절차, 즉 목록에서 **제거 후 재추가**(또는 `tccutil reset Accessibility io.github.olennis.duoicon`)를 적어 두면 오늘 같은 혼선을 줄일 수 있다.
- README 테스트 목록(`README.md:92-102`)에는 AirPods 우선순위, 충전 판정, SF Symbol 존재 검사가 빠져 있다.

---

## 9. 동훈 결정 없이 바로 할 수 있는 개선 Top 5

동작이나 정책을 바꾸지 않고, 되돌리기 쉬운 항목만 골랐다.

1. **Wi-Fi SSID 캐싱(P1)**: `ssid()`를 패널을 열 때, 연결 상태가 바뀔 때, 그 밖에는 10~30초마다만 호출한다. 실측상 타이머 비용의 약 70%가 사라진다. 노력 S.
2. **아이콘 렌더링 건너뛰기 + 볼륨 경로 경량화(P2·P3)**: 입력 키가 같으면 그리지 않고, 슬라이더 드래그에서는 전체 상태를 다시 읽지 않는다. 노력 S.
3. **`build-app.sh` 정리(B1)**: 서명 전에 `rm -rf "$APP"`를 넣고 `--sign "${SIGN_IDENTITY:--}"`로 바꾼다. 기본값이 ad-hoc이라 동작은 같다. 노력 S.
4. **죽은 코드 정리(S1·B3)**: `VolumeKeyMonitor.onActiveChange`와 `check-localization.py`의 `Unmouse` 분기를 제거한다. 노력 S.
5. **README 정합성(D1)**: 프로젝트 구조, AirPods 심볼, 권한 재부여 절차(제거 후 재추가 / `tccutil reset`), 테스트 목록을 고친다. 노력 S.

추가 후보: 볼륨 키 디코딩 순수 함수화 + 셀프테스트 추가(X2), `precondition` 메시지 보강(X1).

## 10. 동훈 결정 필요 항목

| # | 결정 사항 | 선택지 | 리뷰어 의견 |
|---|---|---|---|
| 1 | **로컬 서명 방식**(T1) | A) 기존 Apple Development 인증서(2027-05-26까지 유효) / C) ad-hoc 유지 | **A 추천**. 재빌드해도 권한이 유지된다. 전환할 때 한 번만 권한을 재부여하고, 첫 서명 때 키체인 허용 팝업이 뜬다 |
| 2 | **설치 방식**(B2·T2) | `install-app.sh` 추가 / README에 수동 절차만 / 현행 | 스크립트 추가 추천. 실행 위치를 `/Applications`로 통일 |
| 3 | **공개 레포의 라이선스** | MIT 등 추가 / 현행(All rights reserved, `README.md:152-154`) | 남이 쓰게 할 생각이 없으면 현행으로 충분하다 |
| 4 | **배포/릴리스** | Developer ID + 공증(유료 프로그램 필요, 현재 해당 인증서 없음) / 소스 빌드만 | 개인용이면 소스 빌드만. 배포를 결정하면 C1(구버전 macOS 검증)도 함께 필요 |
| 5 | **로그인 시 자동 실행** | `SMAppService.mainApp` 등록 기능 추가 / 시스템 설정에서 수동 등록 | 현재 코드에 기능이 없다. 수동 등록으로 충분하면 추가하지 않는다 |
| 6 | **폴링 → 이벤트 기반 전환**(P4) | P1·P2 후 측정해서 판단 / 바로 전환 | P1·P2를 먼저 하고 CPU가 0.3%를 넘을 때만 전환 |
| 7 | **리뷰 문서 커밋 여부** | `docs/reviews/` 커밋 / 로컬 보관(gitignore) | 공개 레포라 실행 경로, TCC 로그 같은 로컬 정보가 공개된다. 이메일과 인증서 ID는 이 문서에서 이미 가렸다 |
| 8 | 저전력 모드 관리자 암호 매번 요구 | 현행 유지 / 권한 헬퍼 도입 | 현행 유지 추천(헬퍼는 과잉) |
