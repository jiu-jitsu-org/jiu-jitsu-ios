import SwiftUI
import ComposableArchitecture
import Domain
import DesignSystem

/// 4단계: 출전 부문 — 체급(숫자 kg 이하 · 무제한 · 앱솔루트)을 묻고, 도복/노기·출전 띠는 곁들여 고친다.
///
/// 대회 정보는 한 화면에 하나씩 묻는다. 크게 묻는 건 체급 하나라 체급 숫자를 화면에서 가장 크게 두고,
/// 도복/노기는 그 체급의 조건이라 위에 작게, 무제한·앱솔루트는 숫자 대신 고르는 값이라 바로 아래 한 줄에 둔다.
/// 출전 띠는 지금 띠가 골라진 채 버튼 하나로 두고, 누르면 화면을 흐리게 덮는 휠에서 고친다(#190).
/// 체급표는 단체·대회마다 달라 표에서 고르지 않고 숫자로 받는다.
/// 기억이 안 나거나 귀찮은 사람도 기록을 남기도록 모두 선택 사항이고 '건너뛰기'로 넘길 수 있다.
struct CompetitionDivisionView: View {
    @Bindable var store: StoreOf<CompetitionInfoFeature>

    @FocusState private var isWeightFocused: Bool
    // 입력칸이 직접 들고 있는 글자. 다듬은 값이 store에 이미 있던 값과 같으면 TextField가
    // 다시 그려지지 않아 막은 글자가 남아 보이므로, 칸 쪽에서 되돌린 뒤 store에 넘긴다.
    @State private var weightInput = ""
    // '확인'으로 키보드를 내리는 동안 버튼이 곧바로 '완료'가 되어, 빠르게 두 번 누르면 가려진 줄을 보기 전에 저장될 수 있어 잠시 막는다.
    @State private var isKeyboardClosing = false
    // 체급 묶음을 제목 아래 빈 곳에 맞춰 두려고 스크롤 영역과 묶음 높이를 잰다.
    @State private var scrollHeight: CGFloat = 0
    @State private var blockHeight: CGFloat = 0
    // 숫자를 치기 시작할 때의 위 여백. '건너뛰기'가 숨어 잠깐 넓어진 공간 때문에 묶음이 내려갔다 올라가지 않게 그 이상 늘리지 않는다.
    @State private var focusedTopPaddingCap: CGFloat?

    private enum Metrics {
        static let segmentWidth: CGFloat = 160
        static let optionRowHeight: CGFloat = 40
        // "100.5"까지 들어가는 폭. 입력할 때마다 칸이 늘었다 줄지 않게 고정한다.
        static let weightBoxWidth: CGFloat = 150
        static let weightBoxHeight: CGFloat = 72
        static let weightBoxCornerRadius: CGFloat = 16
        // 숫자와 kg은 한 덩어리로 보이되 붙어 보이지 않게. '이하'는 kg에 붙여 "kg 이하"로 읽히게 한다.
        static let boxUnitSpacing: CGFloat = 12
        static let unitBoundSpacing: CGFloat = 6
        // 칸 밖 24pt 'kg'는 g의 꼬리 때문에 처져 보여 숫자 칸 가운데에 맞게 올린다(시뮬레이터 실측).
        static let unitOpticalOffset: CGFloat = -2.7
        // 무제한·앱솔루트로 꺼진 체급 줄 — 아직 안 쓴 빈칸(진한 칸 + 옅은 00)과 한눈에 갈리게 줄 전체를 옅게 한다.
        static let absoluteDimmedOpacity: Double = 0.35
        // 무제한·앱솔루트 체크 — 켜면 원이 채워지는 체크 표시. 버튼처럼 보이지 않게 글자 옆 작은 원으로만 둔다.
        static let checkCircleSize: CGFloat = 20
        static let checkMarkSize: CGFloat = 14
        // 제목 위아래 여백과 제목 높이 — 이 아래 남은 곳에 체급 묶음을 둔다.
        static let titleTopPadding: CGFloat = 40
        static let titleHeight: CGFloat = 36
        static let titleMinGap: CGFloat = 40
        static let contentBottomPadding: CGFloat = 24
        // 체급 묶음과 출전 띠 사이 — 다른 질문이라 체급 안의 간격보다 넓게 떼어 묶음을 가른다.
        static let beltSectionSpacing: CGFloat = 32
        static let toggleArrowSize: CGFloat = 10
        // 키보드가 오르내려 남는 곳이 바뀔 때 묶음도 키보드와 비슷한 박자로 따라 움직인다.
        static let keyboardFollowAnimation: Animation = .smooth(duration: 0.35)
        // 정가운데는 아래로 처져 보여, 남는 곳을 위 1 : 아래 2로 나눠 살짝 올린다.
        static let blockTopRatio: CGFloat = 1.0 / 3.0
    }

    // 체급 숫자가 화면에서 가장 위계가 높다 — 질문 제목(30pt)보다 크게.
    private static let weightFont = Font.pretendard.custom(weight: .semiBold, size: 48)

    // 펼치고 접는 건 한 동작으로 본다(기본 500ms).
    private static let expandAnimation: Animation = .easeInOut(duration: 0.5)
    // 무제한·앱솔루트·출전 띠는 누르자마자 반응해야 해 더 빠르게, 끝이 부드럽게 멈추도록 한다.
    private static let selectAnimation: Animation = .smooth(duration: 0.3)

    var body: some View {
        VStack(spacing: 0) {
            // 단계를 넘겨도 제목이 흔들리지 않게, 다른 단계처럼 위에서 같은 자리에 둔다.
            // 체급 묶음은 제목과 아래 버튼 사이 빈 곳의 가운데보다 살짝 위에 둔다.
            ScrollView {
                VStack(spacing: 0) {
                    titleSection
                        .padding(.top, Metrics.titleTopPadding)
                        .padding(.bottom, Metrics.titleMinGap)

                    VStack(spacing: 0) {
                        uniformSegment
                            .padding(.bottom, 32)

                        weightSection
                            .padding(.bottom, 16)

                        weightOptionRow
                            .padding(.bottom, Metrics.beltSectionSpacing)

                        beltButton
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { blockHeight = $0 }
                    .padding(.top, blockTopPadding)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, Metrics.contentBottomPadding)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                // 처음 잴 때는 바로 그 자리에 두고, 이후(키보드 등) 바뀔 때만 움직임을 준다.
                if scrollHeight == 0 {
                    scrollHeight = height
                } else {
                    withAnimation(Metrics.keyboardFollowAnimation) { scrollHeight = height }
                }
            }
            .onChange(of: isWeightFocused) { _, isFocused in
                focusedTopPaddingCap = isFocused ? blockTopPadding : nil
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)

            buttonSection
        }
    }

    /// 제목 아래 남은 높이. 묶음이 이보다 크면(작은 화면) 위 여백 없이 이어 붙고 스크롤된다.
    private var centeredAreaHeight: CGFloat {
        max(0, scrollHeight - Metrics.titleTopPadding - Metrics.titleHeight - Metrics.titleMinGap - Metrics.contentBottomPadding)
    }

    /// 남는 곳은 위 1 : 아래 2로 나눈다.
    /// 키보드가 올라오거나 작은 화면이라 남는 곳이 없으면 위 여백을 줄여 체급 칸이 버튼에 가리지 않게 한다.
    private var blockTopPadding: CGFloat {
        let free = max(0, centeredAreaHeight - blockHeight)
        return min(free * Metrics.blockTopRatio, focusedTopPaddingCap ?? .infinity)
    }

    /// 숫자 대신 무제한·앱솔루트를 골라 체급 칸이 꺼졌는지
    private var isWeightOff: Bool { store.isAbsolute || store.isUnlimited }

    // MARK: - View Components

    private var titleSection: some View {
        Text("어떤 체급으로 나갔나요?")
            .font(Font.pretendard.display1)
            .foregroundStyle(Color.component.textfieldDisplay.focus.title)
            .frame(height: Metrics.titleHeight)
            .frame(maxWidth: .infinity, alignment: .center)
    }

    /// 도복/노기 — 체급의 조건이라 질문 바로 아래 작게 둔다.
    private var uniformSegment: some View {
        SegmentControl(
            leftItem: SegmentItem(title: CompetitionUniform.gi.displayName),
            rightItem: SegmentItem(title: CompetitionUniform.noGi.displayName),
            selectedSide: store.uniform.map { $0 == .gi ? .left : .right },
            size: .compact
        ) { side in
            store.send(.view(.uniformSelected(side == .left ? .gi : .noGi)))
        }
        .frame(width: Metrics.segmentWidth)
        .frame(maxWidth: .infinity)
    }

    /// 체급 — "[ 76 ] kg 이하". 바꿀 수 있는 숫자만 칸에 담고, kg 이하는 칸 밖 글자로 둔다.
    private var weightSection: some View {
        HStack(spacing: 0) {
            weightNumberBox
            weightUnit
                .padding(.leading, Metrics.boxUnitSpacing)
            Text("이하")
                .font(Font.pretendard.bodyM)
                .foregroundStyle(Color.semantic.text.secondary)
                .padding(.leading, Metrics.unitBoundSpacing)
        }
        .frame(maxWidth: .infinity)
        // 무제한·앱솔루트를 고르면 숫자는 의미가 없어 흐리게 하고 입력을 막는다. 글자색은 그대로 두고 옅기는 여기 한 곳에서만 준다.
        .opacity(isWeightOff ? Metrics.absoluteDimmedOpacity : 1)
        .disabled(isWeightOff)
        // 꺼진 동안은 칸을 비워 "–"로 보이고, 풀면 입력해 둔 숫자(store에 남겨 둔 값)를 다시 보인다.
        .onChange(of: isWeightOff) { _, isOff in
            if isOff { isWeightFocused = false }
            weightInput = isOff ? "" : store.weightText
        }
    }

    /// 숫자만 담은 칸 — 숫자 길이와 상관없이 폭을 고정해 칠 때 흔들리지 않게 한다.
    private var weightNumberBox: some View {
        TextField(
            "",
            text: $weightInput,
            // 빈칸은 "00", 앱솔루트로 꺼진 칸은 "–" — 글자 모양으로도 두 상태를 가른다.
            prompt: Text(isWeightOff ? "–" : "00").foregroundStyle(Color.semantic.text.tertiary)
        )
        .font(Self.weightFont)
        .foregroundStyle(Color.component.textfieldDisplay.focus.text)
        .tint(Color.component.textfieldDisplay.focus.text)
        .keyboardType(.decimalPad)
        .multilineTextAlignment(.center)
        .focused($isWeightFocused)
        .accessibilityLabel(isWeightOff ? "체급, 입력하지 않음" : "체급, 킬로그램 이하")
        .onAppear { weightInput = isWeightOff ? "" : store.weightText }
        .onChange(of: weightInput) { oldValue, newValue in
            // 정수가 3자리를 넘으면(1000 붙여넣기 등) 잘라서 다른 값으로 바꾸지 않고 입력 전으로 되돌린다.
            let integerDigits = newValue.prefix { $0 != "." && $0 != "," }.filter(\.isNumber).count
            let accepted = integerDigits > 3 ? oldValue : CompetitionInfoFeature.sanitizedWeightText(newValue)
            if accepted != newValue { weightInput = accepted }
            // 무제한·앱솔루트로 칸을 비운 건 화면만 비운 것이라 store의 숫자는 지우지 않는다.
            if !isWeightOff, store.weightText != accepted { store.weightText = accepted }
        }
        .frame(width: Metrics.weightBoxWidth, height: Metrics.weightBoxHeight)
        .background(Color.component.picker.itemSelectedBg)
        .clipShape(RoundedRectangle(cornerRadius: Metrics.weightBoxCornerRadius))
        .contentShape(Rectangle())
        .onTapGesture { isWeightFocused = true }
    }

    /// 프로필 체급 설정의 kg와 같은 크기·색
    private var weightUnit: some View {
        Text("kg")
            .font(Font.pretendard.custom(weight: .medium, size: 24))
            .foregroundStyle(Color.component.picker.unit)
            .offset(y: Metrics.unitOpticalOffset)
    }

    /// 무제한·앱솔루트 — 숫자 대신 고르는 체급이라 숫자 바로 아래 한 줄에 같은 모양으로 나란히 둔다. 둘 중 하나만 켜진다.
    private var weightOptionRow: some View {
        HStack(spacing: 24) {
            checkToggle(title: "무제한", isOn: store.isUnlimited) {
                store.send(.view(.unlimitedToggled), animation: Self.selectAnimation)
            }
            checkToggle(title: "앱솔루트", isOn: store.isAbsolute) {
                store.send(.view(.absoluteToggled), animation: Self.selectAnimation)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func checkToggle(title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // 체크 여부가 글자색만으로는 잘 안 보여, 켜면 체크가 파란 원 안에 들어가게 한다.
            HStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(isOn ? Color.semantic.interactive.primary : Color.semantic.surface.tertiary)
                    Assets.Common.Icon.check.swiftUIImage
                        .resizable()
                        .scaledToFit()
                        .frame(width: Metrics.checkMarkSize, height: Metrics.checkMarkSize)
                        .foregroundStyle(isOn ? Color.semantic.icon.onPrimary : Color.semantic.icon.tertiary)
                }
                .frame(width: Metrics.checkCircleSize, height: Metrics.checkCircleSize)

                Text(title)
                    .font(Font.pretendard.bodyS)
                    .foregroundStyle(
                        isOn
                        ? Color.semantic.text.primary
                        : Color.component.bottomSheet.unselected.listItem.label
                    )
            }
            .frame(height: Metrics.optionRowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// 출전 벨트 — "출전 벨트 [벨트 그림] ⌃⌄". 휠에서 고른 그 벨트 그림을 그대로 보여 주고, 위아래 꺾쇠로 누르면 휠이 열린다는 걸 알린다.
    private var beltButton: some View {
        Button {
            // 띠를 고르려는 것이니 키보드를 내린다.
            isWeightFocused = false
            store.send(.view(.beltButtonTapped), animation: Self.selectAnimation)
        } label: {
            HStack(spacing: 6) {
                Text("출전 벨트")
                    .foregroundStyle(Color.component.bottomSheet.unselected.listItem.label)

                // 띠를 고르기 전에는 그림이 없으니 글자로 둔다.
                if let belt = store.belt {
                    BeltIcon(color: belt.selectButtonColor, size: .regular)
                } else {
                    Text("선택 안 함")
                        .foregroundStyle(Color.semantic.text.primary)
                }

                VStack(spacing: 0) {
                    ForEach([-90.0, 90.0], id: \.self) { degrees in
                        Assets.Common.Icon.chevronRight.swiftUIImage
                            .resizable()
                            .scaledToFit()
                            .frame(width: Metrics.toggleArrowSize, height: Metrics.toggleArrowSize)
                            .rotationEffect(.degrees(degrees))
                    }
                }
                .foregroundStyle(Color.component.bottomSheet.unselected.listItem.followingIcon)
                .accessibilityHidden(true)
            }
            .font(Font.pretendard.bodyS)
            .frame(height: Metrics.optionRowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("출전 벨트")
        .accessibilityValue(store.belt?.displayName ?? "선택 안 함")
        .accessibilityHint("휠에서 고르기")
        .frame(maxWidth: .infinity)
    }

    private var buttonSection: some View {
        VStack(spacing: 4) {
            // 숫자를 치는 동안엔 키보드가 무제한·앱솔루트·출전 띠를 가린다. 이때 '완료'로 바로 저장되면
            // 띠를 바꾸려던 사람도 저장돼 버리므로, 버튼은 '확인'(키보드만 내림)으로 두고 내린 뒤에 '완료'로 저장한다.
            CTAButton(
                title: store.isSaving ? "저장 중…" : (isWeightFocused ? "확인" : "완료"),
                action: {
                    if isWeightFocused {
                        isWeightFocused = false
                        isKeyboardClosing = true
                        Task {
                            try? await Task.sleep(for: .milliseconds(500))
                            isKeyboardClosing = false
                        }
                    } else if !isKeyboardClosing {
                        store.send(.view(.nextButtonTapped))
                    }
                }
            )
            .accessibilityHint(isWeightFocused ? "키보드 닫기" : "")

            // 수정은 보이는 값을 그대로 저장하므로(비우려면 입력을 지우거나 체크를 해제) 건너뛰기는 새 기록에만 둔다.
            // 숫자를 치는 중에도 숨긴다 — 누르면 가려진 줄을 보지 못한 채 저장되기 때문이다.
            if !store.mode.isEdit, !isWeightFocused {
                Button {
                    store.send(.view(.skipButtonTapped))
                } label: {
                    AppButtonConfiguration(title: "건너뛰기", size: .medium)
                }
                .appButtonStyle(.text, size: .medium, height: 44)
                .transition(.opacity)
            }
        }
        // 건너뛰기가 숨고 나타날 때 버튼·내용이 튀지 않게 한 동작으로 움직인다.
        .animation(Self.expandAnimation, value: isWeightFocused)
        // 출전 띠 휠이 열리면 같은 자리에 '확인'이 뜬다. 뒤의 '완료'가 흐림 너머로 파랗게 번져 보이지 않게 숨긴다.
        .opacity(store.isBeltPickerPresented ? 0 : 1)
        .padding(.horizontal, 20)
        .padding(.bottom, store.mode.isEdit ? 24 : 8)
    }
}

// MARK: - Preview

#Preview {
    var state = CompetitionInfoFeature.State(mode: .add, currentBelt: .brown, recentWeightLimit: .under(kg: 76))
    state.step = .division
    return CompetitionDivisionView(
        store: Store(initialState: state) {
            CompetitionInfoFeature()
        }
    )
}

// MARK: - 출전 띠 휠

/// 출전 띠 휠 — 뒤 화면을 흐리게 덮고 MY 벨트 시트와 같은 휠로 띠를 고른다.
/// 굴리는 동안은 화면 값이 바뀌지 않고 '확인'을 눌러야 고른 띠가 된다.
/// 메달·연도 휠처럼 확인 버튼 위 빈 곳 어디를 끌어도 휠이 돈다(#198). 닫기는 '확인'으로 한다.
struct CompetitionBeltPickerOverlay: View {
    let store: StoreOf<CompetitionInfoFeature>
    @State private var pickedBelt: BeltRank

    private enum Metrics {
        static let titlePickerSpacing: CGFloat = 24
        // 제목 한 줄 높이(title2 20pt의 줄 높이)
        static let titleHeight: CGFloat = 24
        // 확인 버튼을 아래 '완료' 버튼과 같은 자리에 둔다 — 새 기록은 건너뛰기(44) + 간격 4 + 아래 여백 8,
        // 수정은 건너뛰기 없이 아래 여백 24(buttonSection과 같은 값).
        static let confirmBottomPadding: CGFloat = 56
        static let editConfirmBottomPadding: CGFloat = 24
        // BeltIcon .regular 폭
        static let beltIconSlotWidth: CGFloat = 32
        // 다섯 칸 휠의 보이는 높이 — SheetPickerView의 칸 높이 × 5 + 기본 칸 간격(8) × 4
        static let wheelViewportHeight: CGFloat = CompetitionWheelPickerMetrics.itemHeight * 5 + 8 * 4
    }

    init(store: StoreOf<CompetitionInfoFeature>) {
        self.store = store
        // 띠가 없으면 휠은 맨 아래 화이트에서 시작한다.
        _pickedBelt = State(initialValue: store.belt ?? .white)
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                // 예전처럼 '제목 + 간격 + 휠 칸' 묶음을 확인 버튼 위 공간의 세로 가운데에 둔다.
                let safeTop = proxy.safeAreaInsets.top
                let groupHeight = Metrics.titleHeight + Metrics.titlePickerSpacing + Metrics.wheelViewportHeight
                let topSpace = max(0, (proxy.size.height - groupHeight) / 2)
                ZStack(alignment: .top) {
                    // 끌기 영역은 화면 맨 위(상태 막대)부터 확인 버튼 위까지다.
                    // 상태 막대 영역까지 덮도록 safe area를 무시해야 휠이 상태 막대 높이만큼 여백을 더 받지 않는다
                    // (더 받으면 가운데 칸이 한 칸 어긋나 다른 띠가 강조된다). 그래서 휠 칸 자리는 화면 맨 위부터 잰다.
                    beltPicker(
                        viewportTop: safeTop + topSpace + Metrics.titleHeight + Metrics.titlePickerSpacing
                    )
                    .ignoresSafeArea(.container, edges: .top)

                    // 제목은 얹기만 하고, 제목 위를 끌어도 휠이 돌게 눌림은 아래로 넘긴다.
                    titleText
                        .frame(height: Metrics.titleHeight)
                        .padding(.top, topSpace)
                        .allowsHitTesting(false)
                }
            }

            CTAButton(title: "확인") {
                store.send(.view(.beltSelected(pickedBelt)), animation: .smooth(duration: 0.3))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, store.mode.isEdit ? Metrics.editConfirmBottomPadding : Metrics.confirmBottomPadding)
        }
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
        }
        // 화면을 누르는 닫기는 없지만, 보이스오버는 두 손가락 문지르기(escape)로 닫을 수 있게 둔다.
        .accessibilityAction(.escape) {
            store.send(.view(.beltPickerDismissed), animation: .smooth(duration: 0.3))
        }
        // 휠이 열린 동안 보이스오버가 뒤 화면(숨긴 완료·건너뛰기 등)으로 가지 않게 이 덮개 안에만 머문다.
        .accessibilityAddTraits(.isModal)
    }

    private var titleText: some View {
        Text("출전 벨트")
            .font(Font.pretendard.title2)
            .foregroundStyle(Color.component.sectionHeader.title)
    }

    // MY 벨트 시트와 같은 순서(블랙이 위, 화이트가 아래).
    // 메달 휠처럼 글자 왼쪽에 띠 그림을 붙이고(띠 칩과 같은 모양), 칸 크기도 메달·연도 휠과 맞춘다.
    /// - Parameter viewportTop: 끌기 영역 위 끝(화면 맨 위)에서 휠 칸 위 끝까지의 거리
    private func beltPicker(viewportTop: CGFloat) -> some View {
        SheetPickerView(
            items: Array(BeltRank.allCases.reversed()),
            selectedItem: pickedBelt,
            displayText: { $0.displayName },
            iconView: { belt, isSelected in
                // 띠 그림 폭이 칸마다 달라도 글자가 옆으로 흔들리지 않게 자리를 가장 큰 띠 폭으로 고정한다.
                AnyView(
                    BeltIcon(color: belt.selectButtonColor, size: isSelected ? .regular : .compact)
                        .frame(width: Metrics.beltIconSlotWidth)
                )
            },
            width: CompetitionWheelPickerMetrics.width,
            itemHeight: CompetitionWheelPickerMetrics.itemHeight,
            // 가운데로 보내지 않고 위 끝에서 viewportTop만큼 띄운다 — 위로 끝까지 올리면 최소 간격에서 멈춘다.
            dragArea: .fill(verticalOffset: -.infinity, minimumTopSpacing: viewportTop),
            style: CompetitionWheelPickerMetrics.style,
            onSelect: { pickedBelt = $0 }
        )
    }
}
