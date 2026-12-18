# DuoIcon apple-design 스킬 리뷰 (2026-12-18)

> 상태: 완료 (2026-12-18). 리뷰 전용, 코드 수정 없음.

## 0. 스킬 확인
- 실제 경로: `/Users/donghun/.claude/skills/apple-design/SKILL.md` (같은 폴더에 `SOURCE.txt`)
- 출처: `SOURCE.txt` 기준 `github.com/emilkowalski/skills` 커밋 `64eb3de`의 `skills/apple-design`, MIT, 2026-11-16 설치.
- 성격: SKILL.md 서두에 "Apple's approach to interface design and fluid, physical motion, **translated for the web**"라고 적혀 있다. WWDC 2018 *Designing Fluid Interfaces*를 중심으로 *Designing Audio-Haptic Experiences*, *The Details of UI Typography*(2020), *Principles of Great Design*(2026)을 웹(CSS, Pointer Events, `requestAnimationFrame`, Motion/Framer Motion)으로 옮긴 문서다. 알려진 설명과 일치한다.
- **macOS 적용 한계**: macOS를 직접 다루는 조항은 없다. macOS가 언급되는 곳은 §16 Familiarity의 "close is always top-left on macOS"와 §16 Flexibility의 "desktop = deep workflows with precise pointer control" 두 군데뿐이다. 메뉴 막대 앱, NSStatusItem, 템플릿 이미지, 앱 아이콘 그리드에 대한 기준은 없다. 그래서 이 리뷰는 **스킬 조항 중 플랫폼과 무관한 원칙**(반응성, 중단 가능성, 스프링, 공간 일관성, 재질, 접근성, 타이포그래피, 8원칙)만 기준으로 쓴다. 스킬에 없는 macOS 고유 기준(HIG의 메뉴 막대 아이콘 규격 등)을 새 기준으로 끌어오지 않았다. 앱 아이콘(§6 범위)은 스킬 기준이 §16 Craft, Familiarity 정도라 지적이 적다.

### 웹 조항 → macOS(SwiftUI/AppKit) 번역표
| 스킬 조항(웹) | DuoIcon에서의 대응 |
|---|---|
| `:active` 즉시 피드백, pointer-down 반응 (§1) | SwiftUI `ButtonStyle`의 `configuration.isPressed`, AppKit `mouseDown`. `.onTapGesture`/`Button` 액션은 mouse-up에서 실행됨 |
| Pointer Events + `setPointerCapture` (§2) | SwiftUI `DragGesture`는 창 밖으로 나가도 추적을 유지함(캡처와 동등) |
| 스프링 `bounce`/`duration` (§4) | SwiftUI `.spring(response:dampingFraction:)` — Apple 원래 파라미터와 1:1 대응 |
| 프레젠테이션 값에서 재시작, 속도 승계 (§3, §5) | SwiftUI 스프링은 진행 중 재타깃 시 현재 값·속도를 이어받음(additive). Core Graphics로 직접 그리는 아이콘은 수동으로 처리해야 함 |
| `transform-origin`을 트리거에 (§7) | `.scaleEffect(anchor:)`, `.transition(.scale(anchor:))` |
| `backdrop-filter` (§12) | `.regularMaterial` 등 SwiftUI Material, `NSVisualEffectView` |
| `prefers-reduced-motion` (§14) | `@Environment(\.accessibilityReduceMotion)`, `NSWorkspace.accessibilityDisplayShouldReduceMotion` |
| `prefers-reduced-transparency` (§14) | `@Environment(\.accessibilityReduceTransparency)`, `NSWorkspace.accessibilityDisplayShouldReduceTransparency` |
| `prefers-contrast: more` (§14) | `@Environment(\.colorSchemeContrast)`, `accessibilityDisplayShouldIncreaseContrast` |
| `requestAnimationFrame` (§11) | `CADisplayLink`(macOS 14+), `TimelineView(.animation)`, 또는 `Timer` |
| Vibration API (§13) | `NSHapticFeedbackManager`(포스 터치 트랙패드), `NSSound` |
| Dynamic Type, `rem` (§15) | macOS에는 시스템 Dynamic Type이 없음. `.font(.body)` 같은 텍스트 스타일 사용이 대응 |

## 1. 시작 상태
- 브랜치 `main`, HEAD `4a93117` (release v1.0.2 - 앱 아이콘 다크 미니멀로 교체), 작업 전 미커밋 변경 없음.
- 실행: `swift build`(디버그, `.build/`만 갱신) 후 `.build/debug/DuoIcon --self-test`를 실행했다. 코드는 수정하지 않았다. 결과는 `PASS: … panel rendering`, 라이브 상태는 `100% - 충전 완료, 연결됨, volume 0.125`였다.
- 확인한 렌더: `/tmp/duoicon-panel.png`, `-panel-dark.png`, `-panel-low.png`, `-island.png`, `-icons.png`(2026-12-18 09:21 생성). 앱 아이콘은 2026-12-15에 만든 `/tmp/duoicon-appicon-sheet-*.png`를 다시 봤다.
- 렌더 한계: 정지 이미지라서 **모션(스프링, 전환, 눌림)은 코드로만 판단했다.** 실제 앱 실행, 화면 녹화, 슬로 모션 확인(스킬 §17)은 하지 않았다. 실행 중인 앱은 건드리지 않았다. 패널 렌더의 노란 🚫 박스는 `ImageRenderer`가 AppKit 컨트롤(암호 입력칸, 토글)을 못 그려서 생긴 것이고 앱 문제가 아니다.

## 2. 기존 확정 결정 (충돌 표시 기준)
| # | 결정 | 근거 |
|---|---|---|
| D1 | 앱 아이콘: 다크 미니멀(차콜 둥근 사각형 + 흰 배터리 아크·Wi-Fi·볼륨 점 4개), 2026-12-15 확정 | 지시문, 커밋 `4a93117`, `scripts/render-app-icon.swift` |
| D2 | 패널 종료는 길게 누르기, `⌘Q`와 오른쪽 클릭 메뉴는 즉시 종료 | `CHANGELOG.md:21`, `PanelView.swift:918` |
| D3 | 손쉬운 사용 권한은 실행 시 묻지 않고 패널 카드나 오른쪽 클릭 메뉴에서만 요청 | `main.swift:67-69` 주석, `CHANGELOG.md` Unreleased |
| D4 | 접근성 카드에 "− 로 제거 → 다시 추가 → 재실행" 안내 상시 표시(v1.0.1, 2026-12-12 디자이너 리뷰 B3 반영) | `PanelView.swift:493-500` |
| D5 | AirPods 출력 중에는 중앙 심볼을 AirPods로 고정 (코드 주석상 의도, 동훈 결정은 미기록) | `main.swift:384-386` |

표기: 지적마다 **위치 / 스킬 조항 / 현재 상태 / 권장 수정(작업량) / 등급**. 기존 결정과 부딪히면 **⚠ 기존 결정과 충돌(Dn)**으로 표시했다.

---

## 3. 메뉴 막대 아이콘

잘된 점 (스킬 부합):
- 클릭은 mouse-**down**에서 패널을 연다(`main.swift:83` `sendAction(on: [.leftMouseDown, …])`). §1 "Respond on pointer-down"에 맞는다.
- 중앙 심볼 전환은 진행 중에 끼어들면 **현재 화면 값에서** 다시 시작한다(`CenterTransition.set`의 `source = layers(at: now)`, `main.swift` `CenterTransition`). §3 "Always animate from the presentation value"를 직접 구현했고, 셀프테스트(`interrupted` 케이스)로도 검증된다.

### M1. AirPods 표시가 경고(저배터리)와 Wi-Fi 끊김을 가린다 — P1 · ⚠ 기존 결정과 충돌(D5, 코드 의도)
- 위치: `main.swift:384-386` `if isAirPodsConnected { return .airPods }`
- 스킬 조항: §16 Tactical "Feedback comes in four kinds: status, completion, warning, error … **warn before problems**", §13 Utility "Reserve … for meaningful moments".
- 현재: AirPods가 기본 출력이면 볼륨 피드백, 10% 진입 시 3초 배터리 경고, Wi-Fi 끊김(`wifi.slash`)이 아이콘 중앙에서 사라진다. 지속 상태(AirPods)가 일시 경고보다 우선이다. 아크는 빨갛게 남는다.
- 권장: 우선순위를 경고(저배터리) > 일시 피드백(볼륨) > Wi-Fi 끊김 > AirPods > Wi-Fi 연결로 바꾼다. `CenterNotice.update`의 반환 순서만 바꾸면 되고, 셀프테스트 기대값(`== .airPods` 케이스)도 수정해야 한다. 작업량 **S (약 1시간)**. 동훈 확인이 먼저 필요하다(2026-12-12 리뷰에서도 미결정).

### M2. 메뉴 막대 비활성 색이 "대비 높이기"를 따르지 않는다 — P2
- 위치: `main.swift:607-612` `inactiveColor` (흰 35% / 검정 28%)
- 스킬 조항: §14 "`prefers-contrast: more` — near-solid backgrounds with a defined, contrasting border" → macOS `NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast`.
- 현재: 꺼진 볼륨 점과 아크 트랙의 알파가 고정값이다.
- 권장: 대비 높이기가 켜져 있으면 알파를 0.5 안팎으로 올린다. `StatusIcon.Key`에 플래그를 하나 추가해야 다시 그려진다. 작업량 **S (30분)**.

## 4. 팝오버/카드 패널

잘된 점:
- 열기와 닫기가 같은 경로(위쪽 기준 scale 0.88 + opacity)라서 §7 "Enter and exit along the same path"에 맞는다(`PanelView.swift:48-49`).
- 아일랜드에서 패널로 넘어갈 때 같은 둥근 도형이 커진다(`SurfaceView`). §8 "Control Center modules grow up and out"의 좋은 사례다.
- 슬라이더는 드래그 중 1:1로 따라가고(`PanelView.swift:587` `DragGesture(minimumDistance: 0)`), 드래그하는 동안 타이머 값이 썸을 움직이지 않는다(`PanelModel.isDraggingVolume`). §1, §2에 부합한다.
- 종료 버튼은 누르는 동안 진행 채움을 보여 준다. §1 "Feedback … continuous during the interaction"에 부합한다.

### P1. 기본 스프링이 튄다(감쇠 0.74) — P1
- 위치: `PanelView.swift:6` `Motion.spring` = `.spring(response: 0.38, dampingFraction: 0.74)`, `:10` `Motion.snap` = 0.86. 패널 열기/닫기, 아일랜드↔패널 변형, 카드 펼치기, 접근성 카드, 배터리 아크, 숫자 롤링에 모두 쓰인다(`:55-58`, `:292-293`, `:792`).
- 스킬 조항: §4 "Start most UI at **damping 1.0** … Add bounce (~0.8) **only when the gesture itself carried momentum** … Overshoot on a menu that just faded in feels wrong." 기본값 표: `damping 1.0, response 0.3–0.4`.
- 현재: 클릭으로 열리는 패널과 키로 뜨는 아일랜드가 0.74로 오버슈트한다(scale 0.88→1을 지나쳤다가 돌아옴). 사용자가 던진(momentum) 동작이 없는 표면이다.
- 권장: `Motion.spring`을 `.spring(response: 0.35, dampingFraction: 1.0)`로, `Motion.snap`을 `dampingFraction: 1.0`으로 바꾼다. 상수 2개만 바꾸면 된다. 작업량 **S (30분, 체감 확인 포함)**.

### P2. 눌림 피드백이 없는 버튼이 많다 — P1
- 위치: `ExpandCard` 헤더 버튼(`PanelView.swift:167-186`, `.buttonStyle(.plain)`), Wi-Fi 다시 검색(`:322-325`), `NetworkRow`(`:407`, hover만 있음), `RollLink`(`:820`), `RefreshButton`(`:888`), 아일랜드 탭(`:83` `.onTapGesture`). `MuteToggle`(`:640-649`)은 눌림 축소 애니메이션을 **액션 클로저 안에서**(즉 mouse-up 뒤에) 시작한다.
- 스킬 조항: §1 "**Respond on pointer-down, not on release.** Highlight a button the instant it's pressed", §10 "highlight on touch-down (instant), commit on touch-up".
- 현재: `PillButtonStyle`(`:518-531`)만 `configuration.isPressed`로 눌림을 표시한다. 나머지는 손을 뗄 때까지 아무 변화가 없다.
- 권장: 공용 `PressableStyle`(isPressed일 때 `scaleEffect(0.97)` + 배경 `primary.opacity(0.06)`, 100ms)을 만들어 위 버튼에 적용한다. `MuteToggle`은 `pressed` 상태 대신 이 스타일을 쓴다. 아일랜드는 `Button`으로 바꾸거나 같은 스타일을 적용한다. 작업량 **S~M (1~2시간)**.

### P3. 새로 고침에 인위적 지연이 있다(0.8초 스피너 + 1.3초 잠금) — P1
- 위치: `PanelView.swift:853-862` `RefreshButton`
- 스킬 조항: §1 "Audit debounces, **artificial timers**, transition waits … Anything on the input path that isn't essential is a regression."
- 현재: `refresh()`는 동기 호출이라 즉시 끝나는데, 0.8초 동안 가짜 로딩을 보여 준 뒤 1.3초 동안 "업데이트됨"을 표시한다. 그 2.1초 동안 `guard phase == .idle` 때문에 다시 누를 수 없다.
- 권장: 누르면 바로 갱신하고 체크 표시를 약 0.8초 보여 준다(로딩 단계 제거). 재입력 잠금도 없앤다. 작업량 **S (20분)**.

### P4. Reduce Motion에서 큰 표면이 갑자기 나타나고 사라진다 — P1
- 위치: `PanelView.swift:5-11` (`reduceMotion ? nil`), `:55-58`; `main.swift:333` (`reducedMotion ? 0`)
- 스킬 조항: §14 "Reduced motion doesn't mean *no* feedback — … replace slides/springs/parallax with **short opacity cross-fades** … avoid … abrupt brightness jumps."
- 현재: Reduce Motion이 켜져 있으면 애니메이션이 `nil`이 되어 패널(폭 300pt, 높이 수백 pt), 아일랜드, 카드 펼침, 메뉴 막대 중앙 심볼이 모두 한 프레임에 바뀐다. 스케일 0.88도 그대로 적용되지 않고 바로 1로 간다.
- 권장: `Motion.spring(true)`가 `nil` 대신 `.easeOut(duration: 0.15)`를 반환하게 하고, Reduce Motion일 때는 scale을 1로 고정한 채 opacity만 바꾼다. 아이콘 전환도 0 대신 약 0.12초 크로스페이드로 바꾼다. 작업량 **S~M (1~1.5시간)**.

### P5. 슬라이더 썸을 잡으면 잡은 위치로 값이 튄다 — P2
- 위치: `PanelView.swift:587-593`
- 스킬 조항: §2 "respect the offset from *where they grabbed it*. Snapping to the element's center on grab breaks the illusion."
- 현재: 첫 `onChanged`에서 포인터 x를 그대로 값으로 쓴다. 트랙 클릭으로 바로 이동하는 것은 macOS 관례라 괜찮지만, 4pt 썸을 살짝 비켜 잡으면 최대 반 칸 정도 값이 튄다(소리가 즉시 바뀜).
- 권장: 시작점이 썸 ±8pt 안이면 grab offset을 기억해 상대 이동으로 처리하고, 그 밖이면 지금처럼 바로 이동한다. 작업량 **S (1시간)**.

### P6. 길게 눌러 종료 — P2 · ⚠ 기존 결정과 충돌(D2)
- 위치: `PanelView.swift:894-933` `HoldToQuitButton`(1.1초), README "1-second"
- 스킬 조항: §16 Agency "a confirmation … only for **genuinely destructive, irreversible actions** (use sparingly)", Familiarity "things that look the same must behave the same".
- 현재: 메뉴 막대 앱을 종료하는 것은 다시 실행하면 되는 일인데 1.1초 누르기를 요구한다. 오른쪽 클릭 메뉴와 `⌘Q`는 즉시 종료라서 같은 동작이 표면마다 다르게 작동한다. 다만 잘못 눌러 종료되는 것을 막으려고 의도적으로 정한 것이다(D2).
- 권장: **결정을 유지한다면** 시간을 0.6초로 줄이고 README의 "1-second"를 실제 값과 맞춘다. 결정을 바꾼다면 일반 버튼으로 돌린다. 작업량 **S (20분)**. 동훈 판단 사항이다.

### P7. 머티리얼 위에 반투명 카드가 겹치고 그림자가 크기와 무관하다 — P2
- 위치: `PanelView.swift:135-145` `CardBackground`(다크 `white 0.07`, 라이트 `white 0.72`), `:41` `.regularMaterial`, `:47` 그림자 고정(radius 16)
- 스킬 조항: §12 "**Never stack a light translucent surface on another** — legibility collapses", "Bigger surfaces should read as thicker: stronger blur + a deeper shadow than small chips."
- 현재: 다크 모드 카드는 7% 흰색이라 사실상 머티리얼 위의 또 다른 반투명 층이다. 아일랜드(236×48)와 패널(300×수백)이 같은 그림자를 쓴다. 다크 렌더에서 카드 경계가 약하게 보인다.
- 권장: 다크 카드를 불투명에 가까운 색(`Color(white: 0.2).opacity(0.85)` 정도)으로 올리거나 `.thickMaterial`을 쓴다. 그림자는 아일랜드 radius 10/y 6, 패널 18/y 12로 나눈다. 작업량 **S (1시간)**.

### P8. 투명도 줄이기와 대비 높이기를 커스텀 색이 따르지 않는다 — P2
- 위치: `PanelView.swift:141` `CardBackground`, `:147` `tileFill`(primary 7%), `:101` 아일랜드 틱(secondary 35%), `:561-562` 슬라이더 틱, `:760` `SignalBars`(secondary 30%)
- 스킬 조항: §14 "`prefers-reduced-transparency` — raise background opacity, drop the blur", "`prefers-contrast: more` — near-solid backgrounds with a defined, contrasting border."
- 현재: `.regularMaterial`은 시스템이 알아서 불투명하게 바꾸지만, 그 위의 알파 고정 색은 그대로다. `accessibilityReduceTransparency`와 `colorSchemeContrast`는 코드 어디에서도 읽지 않는다.
- 권장: 두 환경값을 읽어 꺼진 틱과 타일 알파를 올리고(0.3→0.55), 대비 높이기일 때 카드 테두리를 `primary.opacity(0.25)`로 둔다. 작업량 **M (2시간)**.

### P9. 글자 크기가 고정 소수 pt이고 형제 카드끼리 숫자 위계가 다르다 — P2
- 위치: `PanelView.swift` 전반(`11.5`, `12.5`, `10.5` pt), 배터리 퍼센트 20pt(`:296`) vs 음량 퍼센트 13pt(`:220`)
- 스킬 조항: §15 "Build hierarchy from weight + size + leading **as a set**", "Default to the platform's system font … it already ships … tracking tables" → macOS 텍스트 스타일(`.body` 13, `.callout` 12, `.subheadline` 11, `.caption` 10).
- 현재: 시스템 서체는 쓰지만 크기를 임의의 소수로 지정해서 텍스트 스타일의 자간과 행간 튜닝을 받지 못한다. 같은 구조의 카드인데 배터리 숫자만 크다.
- 권장: 텍스트 스타일로 정리한다(제목 `.body.weight(.semibold)`, 부제 `.subheadline`, 상세 `.callout`). 카드 숫자는 둘 다 `.title3`(15) 또는 둘 다 20으로 맞춘다. 작업량 **S~M (1.5시간, 렌더 비교 포함)**.

### P10. 작은 히트 타깃 — P2
- 위치: `PanelView.swift:322-327` Wi-Fi "다시 검색"(10pt 아이콘, 패딩 없음), `RollLink` 높이 17pt
- 스킬 조항: §10 "Add ~10px of hysteresis/hit padding around the target."
- 현재: 다시 검색 버튼의 실제 클릭 영역이 아이콘 크기(약 12×12pt)다.
- 권장: `.frame(width: 24, height: 24).contentShape(Rectangle())`로 넓힌다. 작업량 **S (15분)**.

### P11. 화면 가장자리에서 패널이 아이콘이 아닌 곳에서 커진다 — P2
- 위치: `PanelView.swift:48` `.scaleEffect(…, anchor: .top)`, `StatusPanel.swift:85-91` (화면 안쪽 8pt로 위치 보정)
- 스킬 조항: §7 "Anchor interactions to their source … set `transform-origin` to the trigger."
- 현재: 보정이 일어나면 패널 가운데가 아이콘에서 벗어나는데, 스케일 기준점은 여전히 패널 위쪽 가운데다. 아이콘이 화면 오른쪽 끝에 있을 때 패널이 엉뚱한 곳에서 자라난다.
- 권장: 컨트롤러가 아이콘 midX의 패널 내 상대 위치를 모델에 넘기고, 그 값으로 `UnitPoint(x: …, y: 0)` 기준점을 만든다. 작업량 **S (30분)**.

### P12. 닫은 직후 0.3초 동안 다시 열 수 없다 — P2
- 위치: `StatusPanel.swift:145` `systemUptime - lastDismissal > 0.3`
- 스킬 조항: §3 "**Never lock out input during a transition.** … A closing modal the user grabs again should follow the finger — not finish closing first, then reopen."
- 현재: 바깥 클릭으로 닫힐 때 아이콘 클릭이 곧바로 다시 여는 것을 막는 가드다. 하지만 Esc나 `⌘W`로 닫은 뒤 0.3초 안에 아이콘을 누르면 아무 반응이 없다.
- 권장: 가드를 "아이콘 클릭으로 닫힌 경우(전역 모니터가 아이콘 창 클릭으로 닫은 경우)"로만 좁힌다. 다른 경로로 닫혔을 때는 닫히는 도중에도 다시 열리게 한다(`open()`은 이미 `orderOut`을 취소하고 현재 값에서 스프링을 이어 간다). 작업량 **S (30분, 실기기 검증 필요)**.

## 5. 볼륨 HUD 아일랜드

잘된 점:
- 아이콘 바로 아래에서 등장하고 같은 경로로 사라진다(§7). 포인터를 올리면 수명이 연장되고(`StatusPanel.swift:218`), 눌러서 패널로 확장된다(§8).
- 숫자는 `contentTransition(.numericText)`로 바뀌어 연속 입력 중에도 끊김 없이 이어진다(§3).
- 이벤트 탭은 Wi-Fi 조회와 그리기 전에 반환되어 입력 경로가 짧다(`main.swift` `volumeKeys.handle`, §1).

등장 때 튀는 문제는 P1(감쇠), 탭 피드백은 P2, Reduce Motion 처리는 P4에 포함했다. 아일랜드에만 해당하는 항목은 아래 하나다.

### I1. 볼륨 키를 가로채면 시스템 피드백 소리가 사라질 수 있다 — P2 (실기기 확인 필요)
- 위치: `VolumeKeyMonitor.swift` 콜백의 `return nil`(키 소비)
- 스킬 조항: §13 Causality·Harmony "the visual, the sound … must fire on the **same frame**", Utility.
- 현재: macOS의 "음량 변경 시 피드백 재생"을 켠 사용자는 볼륨 키를 누를 때 '톡' 소리를 기대한다. DuoIcon이 키를 소비하면 시각 피드백(아일랜드)만 남고 소리는 없을 수 있다. 2026-12-12 리뷰 B8-①에서 제기했지만 아직 확인되지 않았다.
- 권장: 먼저 실기기에서 확인한다. 소리가 사라진다면 `com.apple.sound.beep.feedback` 설정이 켜져 있을 때 아일랜드 갱신과 같은 프레임에 시스템 피드백 소리를 재생한다. 작업량 **S~M (확인 15분 + 구현 1시간)**.

## 6. 설정 화면

- **해당 화면 없음.** 앱 자체 설정 창은 없고, 카드마다 시스템 설정(사운드, Wi-Fi, 배터리, 손쉬운 사용) 바로가기만 있다(`main.swift:91-104`, `:306-318`). 스킬 §16 Purpose의 "decide what *not* to build"에 비춰 보면 개인 앱으로 타당하다. 새 설정 화면은 권하지 않는다.

### S1. 쓰이지 않는 "Settings…" 문자열 — P2
- 위치: `Resources/en.lproj/Localizable.strings:30`, `ko.lproj/Localizable.strings:30`
- 스킬 조항: §16 Craft "Nothing is random".
- 현재: 코드에서 참조하지 않는 키다(2026-12-12 리뷰 D7에서도 지적).
- 권장: 삭제하고 `scripts/check-localization.py`를 실행한다. 작업량 **S (10분)**.

## 7. 권한 온보딩 (손쉬운 사용, 위치)

잘된 점:
- 손쉬운 사용 권한은 사용자가 "권한 허용"을 누를 때만 요청하고, 그 전에 이유를 설명한다(D3, `PanelView.swift` `AccessCard`). §16 Responsibility "ask at the right moment, only for what's needed, transparently"에 정확히 맞는다.
- 위치 권한은 처음 패널을 열 때, Wi-Fi 이름이 필요한 맥락에서만 요청한다(`main.swift:173`).
- 허용되면 0.5초 주기 갱신 중에 "허용됨" 체크로 바뀐다(`PanelModel.swift:78-83`). 완료 피드백이 있다.

### O1. "허용 대기 중…"이 끝나지 않고, 문제 해결 안내가 처음부터 항상 보인다 — **P0** · ⚠ 기존 결정과 충돌(D4, 표시 위치만)
- 위치: `PanelView.swift:476-525` `AccessCard`, `:513` `.waiting`, `:493-500` 재등록 안내 + 설정 링크; `PanelModel.swift:98` (패널을 다시 열 때만 `.idle`로 복귀)
- 스킬 조항: §16 Tactical "Feedback comes in four kinds: status, completion, warning, **error** … expose ongoing status", Simplicity "**Show the common path first, advanced options one level deeper**", Wayfinding "Never trap the user."
- 현재:
  1. "권한 허용"을 누르면 버튼이 "허용 대기 중…"으로 바뀌고 비활성화된다. 시스템 목록에 옛 항목이 남아 "켜져 있는데 신뢰되지 않는" 경우(2026-12-12 밤에 실제로 겪은 상황)에는 끝나지 않는다. 오류 상태가 없어서 패널을 닫았다 열어야 버튼이 돌아온다.
  2. 반대로 "목록에 이미 있는데 동작하지 않나요? …" 문제 해결 문단과 설정 링크는 **처음 보는 사용자에게도 항상** 보인다. 렌더(`/tmp/duoicon-panel.png`)에서 접근성 카드가 패널 높이의 약 30%를 차지해 음량 카드를 아래로 밀어낸다.
- 권장:
  - 처음에는 설명 + [나중에] [권한 허용]만 보여 준다.
  - "허용 대기 중…"이 약 5초 지나도 `volumeHUDActive`가 오지 않으면 대기 상태를 끝내고 경고 상태로 바꾼다. 이때 재등록 안내 문단과 "손쉬운 사용 설정 열기" 링크를 펼치고, 버튼은 "다시 시도"로 바꿔 다시 누를 수 있게 한다.
  - `ad-hoc` 서명 경고 상황뿐 아니라 사용자가 거부한 경우도 같은 흐름으로 처리된다.
  - D4의 **안내 내용은 그대로 두고 보이는 시점만** 바꾸므로 결정을 뒤집지는 않는다. 그래도 표시 방식이 바뀌니 동훈 확인을 받는다.
  - 작업량 **M (2~3시간)**: `AccessRequest`에 `.stalled` 상태 추가, 타이머, 셀프테스트 케이스 추가.

## 8. 앱 아이콘 (D1 확정안)

- 스킬에서 앱 아이콘에 적용할 수 있는 조항은 §16 Craft("clear iconography", "colors that adapt")와 Familiarity("metaphors … neither too literal nor too abstract") 정도다.
- 확정안은 메뉴 막대 글리프와 같은 조형 언어(배터리 아크, 시스템 Wi-Fi 메타포, 점 4개)라서 메뉴 막대 아이콘과 앱 아이콘이 같은 앱으로 읽힌다. Familiarity에 부합한다.
- 16·32px 단순화 변형이 있다(`scripts/render-app-icon.swift`). 접근성 권한 목록(작은 아이콘으로 앱을 찾아야 하는 곳)에서 알아보기 쉬워서 O1 흐름의 길찾기(Wayfinding)에도 도움이 된다.
- **지적 없음.** D1과 충돌하는 제안도 없다. (스킬에는 macOS 아이콘 그리드나 다크/틴트 아이콘 변형에 관한 조항이 없으므로 그 관점의 검토는 이 리뷰 범위 밖이다.)

---

## 9. 요약

| 등급 | 개수 | 항목 |
|---|---|---|
| P0 | 1 | O1 |
| P1 | 5 | M1, P1, P2, P3, P4 |
| P2 | 11 | M2, P5, P6, P7, P8, P9, P10, P11, P12, I1, S1 |

**전체 집계: P0 1 / P1 5 / P2 11.**

기존 결정과 충돌: M1(D5), P6(D2), O1(D4, 표시 시점만). D1(앱 아이콘)과 충돌하는 지적은 없다.

**가장 중요한 지적 3개**
1. **O1 (P0)**: 권한 "허용 대기 중…"이 실패해도 끝나지 않고, 문제 해결 안내는 처음부터 상시 노출된다. 대기 시간 초과 → 경고 상태 → 그때 안내 펼치기 순서로 바꾼다.
2. **P1 + P4 (P1)**: 모든 표면의 기본 스프링이 튄다(감쇠 0.74 → 1.0). Reduce Motion에서는 큰 패널이 갑자기 나타난다(→ 짧은 크로스페이드). 둘 다 `Motion` 헬퍼 한 곳에서 대부분 해결된다.
3. **P2 (P1)**: 대부분의 커스텀 버튼(카드 헤더, 새로 고침, 네트워크 행, 아일랜드)이 손을 뗄 때까지 눌림 피드백이 없다. 공용 눌림 스타일 하나로 해결한다.

**전부 수정할 경우 예상 작업량**: 약 17~19시간(구현 약 14시간 + 실기기 확인과 셀프테스트 보강 약 4시간), **2.5일 안팎**. P0과 P1만 하면 약 7~8시간(1일)이다. M1, P6, O1은 동훈 확인 후 착수한다.

---

**이 리뷰에서 코드 수정, 커밋, 푸시, 설치, 게시는 하지 않았다.** 레포에서 바뀐 것은 이 파일(미커밋)뿐이다. `swift build`로 `.build/`(gitignore 대상)가 갱신되었고, 셀프테스트 렌더가 `/tmp/duoicon-*.png`를 덮어썼다.
