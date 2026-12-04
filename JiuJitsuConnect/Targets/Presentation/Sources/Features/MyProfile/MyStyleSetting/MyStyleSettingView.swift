//
//  MyStyleSettingView.swift
//  Presentation
//
//  Created by suni on 2/22/26.
//

import SwiftUI
import ComposableArchitecture
import DesignSystem
import CoreKit
import Domain

public struct MyStyleSettingView: View {
    @Bindable var store: StoreOf<MyStyleSettingFeature>

    /// 카드가 처음 들어오는 동작(멀리서 세 바퀴)을 마친 단계. 단계(포지션 · 기술 · 서브미션)마다 처음 한 번만 한다.
    ///
    /// 가입 흐름은 화면을 그대로 둔 채 단계만 바꾼다. 마친 여부(Bool)를 단계가 바뀐 뒤 끄면
    /// 새 카드가 아직 마친 값으로 만들어져 들어오지 않으므로, 어느 단계에서 마쳤는지를 기억한다.
    @State private var revealedType: MyStyleSettingType?

    private var isRevealed: Bool { revealedType == store.settingType }

    /// 아래 줄 칸과 큰 카드의 자리 — 바꿀 때 새 카드가 누른 칸에서 떠오르게 출발점을 잰다
    @State private var swapGeometry = CardSwapGeometry()

    /// '+ 선택하기'를 누르면 아래 고르는 줄이 잠깐 밝아지고 커진다 — 고르는 곳은 아래 줄이라고 알린다(QA A6-5)
    @State private var lineHighlight = false
    @State private var lineHighlightTask: Task<Void, Never>?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(store: StoreOf<MyStyleSettingFeature>) {
        self.store = store
    }
    
    // MARK: - Layout Constants
    
    fileprivate enum CardMetrics {
        enum Size {
            static let selectedWidth: CGFloat = 73.53
            static let selectedHeight: CGFloat = 88
            static let unselectedWidth: CGFloat = 55
            static let unselectedHeight: CGFloat = 65
        }
        
        enum CornerRadius {
            static let selected: CGFloat = 19.29
            static let unselected: CGFloat = 14.4
        }
        
        enum Spacing {
            static let horizontal: CGFloat = 8
            static let containerPadding: CGFloat = 36
        }
        
        enum Font {
            static let size: CGFloat = 16  // 선택/비선택 모두 동일
        }
        
        enum Padding {
            static let selectedTop: CGFloat = 20
            static let unselectedTop: CGFloat = 14.7
        }

        /// 고른 카드만 조명을 받게 나머지 카드는 어둡게 가라앉힌다
        static let dimmedOpacity: Double = 0.3
        /// 줄을 강조하는 동안 커지는 비율
        static let highlightScale: CGFloat = 1.08
    }

    private enum StageMetrics {
        static let cardSize = StyleCardMetrics.size
        static let topSpacing: CGFloat = 26
        static let cardToLineSpacing: CGFloat = 29
        /// 아래 고르는 줄 높이(`selectedStylesPreview`)
        static let lineHeight: CGFloat = 120
        /// '나중에' — 밝은 홀로그램 바탕에서도 읽히게 반투명 짙은 바탕을 깐다
        static let laterBackground = Color(hex: "#14092A").opacity(0.45)
        static let laterBorder = Color.white.opacity(0.18)
        /// 카드 바꾸기 — 새 카드가 누른 칸에서 떠올라 제자리로 온다
        static let swapAnimation: Animation = .spring(duration: 0.5, bounce: 0.15)
        /// 동작 줄이기를 켰으면 크기 · 자리는 그대로 두고 짧게 겹쳐 바꾼다
        static let reducedSwapAnimation: Animation = .easeInOut(duration: 0.2)
        /// 이전 카드는 제자리에서 이만큼 줄며 사라진다
        static let outgoingScale: CGFloat = 0.9
        /// 아래 줄 강조 — 켜짐 0.2초, 유지 1.2초, 꺼짐 0.3초
        static let highlightOn: Animation = .easeOut(duration: 0.2)
        static let highlightHold: Duration = .seconds(1.2)
        static let highlightOff: Animation = .easeIn(duration: 0.3)
    }

    public var body: some View {
        content
            .onDisappear { lineHighlightTask?.cancel() }
    }

    private var content: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                mainScrollView
                
                // 완료 버튼 영역
                Spacer()
                    .frame(height: 59) // 버튼 높이만큼 공간 확보
            }
            
            // 완료 버튼
            completeButton
        }
        // 내 띠 색 홀로그램 바탕 — 아래쪽은 바탕이 어두워져 완료 버튼 뒤가 가라앉는다
        .background(VelvetStageBackground(beltRank: store.beltRank))
        // 아래 '완료' 버튼을 가리지 않도록 버튼 위에 띄운다.
        .toast(
            store.toast,
            bottomPadding: 120,
            onSwipe: { store.send(.view(.toastSwiped)) },
            onButtonTapped: { _ in store.send(.view(.toastSwiped)) }
        )
        // 특기/최애 탭이 없어져(#118) 무엇을 고르는 화면인지 제목에서 알린다
        .navigationTitle("최애 \(store.settingType.title)")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .tabBar)
        // 어두운 바탕이라 상태 바 글자를 밝게 한다
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("최애 \(store.settingType.title)")
                    .font(.pretendard.custom(weight: .semiBold, size: 17))
                    .foregroundStyle(Color.white)
            }

            ToolbarItem(placement: .topBarLeading) {
                backButton
            }
            .sharedBackgroundVisibility(.hidden)
            
            // 고친 값을 버리고 나가는 건 왼쪽 뒤로가기 하나로 한다. 수정 모드엔 '나중에'가 맞지 않아 두지 않는다(QA A6-8 · R-8).
            if store.mode == .register {
                ToolbarItem(placement: .topBarTrailing) {
                    resetButton
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
    }
    
    // MARK: - Main Content Views
    
    private var mainScrollView: some View {
        GeometryReader { proxy in
            ScrollView {
                // 특기/최애 탭이 빠져(#118) 남는 높이는 카드 위아래로 나눠, 고르는 줄은
                // 탭이 있던 때처럼 완료 버튼 바로 위에 붙인다.
                VStack(spacing: 0) {
                    Spacer(minLength: StageMetrics.topSpacing)

                    // 메인 카드
                    styleCardsView(scale: cardScale(availableHeight: proxy.size.height))

                    Spacer(minLength: StageMetrics.cardToLineSpacing)

                    // 선택 가능한 스타일 미리보기 (스크롤뷰 내부)
                    selectedStylesPreview
                }
                .frame(minHeight: proxy.size.height)
                // 큰 카드와 아래 줄 칸의 자리를 같은 기준으로 잰다
                .coordinateSpace(.named(CardSwapGeometry.space))
            }
        }
        // 조명 윗부분이 스크롤 경계에서 잘리지 않게 한다
        .scrollClipDisabled()
        .scrollEdgeEffectStyle(.soft, for: .top)    // 상단 부드러운 페이드
        .scrollEdgeEffectStyle(.soft, for: .bottom) // 하단 부드러운 페이드
    }
    
    /// 키가 낮은 화면(iPhone SE)에선 큰 카드를 줄여 아래 고르는 줄이 완료 버튼 뒤로 숨지 않게 한다(QA R-4).
    /// 카드 그림은 그대로 두고 크기만 비율대로 줄인다.
    private func cardScale(availableHeight: CGFloat) -> CGFloat {
        let fixedHeight = StageMetrics.topSpacing + StageMetrics.cardToLineSpacing + StageMetrics.lineHeight
        let cardHeight = availableHeight - fixedHeight
        guard cardHeight > 0 else { return 1 }
        return min(1, cardHeight / StageMetrics.cardSize.height)
    }

    private func styleCardsView(scale: CGFloat) -> some View {
        let styles = store.availableStyles
        let selectedIndex = styles.firstIndex { $0.id == store.selectedFavoriteStyle?.id }

        // 고른 것을 풀거나 처음 고를 때 이전 카드와 새 카드가 잠깐 겹쳐 지나가도록 ZStack에 둔다
        return ZStack {
            if let selectedIndex {
                // 고른 카드가 가운데서 돌고 양옆 카드가 비켜 선다. 옆 카드를 누르거나 밀어 바꾼다.
                VelvetCardStage(
                    category: store.settingType.title,
                    styles: styles,
                    selectedIndex: selectedIndex,
                    beltRank: store.beltRank,
                    entrance: isRevealed ? .select : .intro,
                    onSelect: { styleTapped(styles[$0]) }
                )
                .onAppear { revealedType = store.settingType }
                // 다음 단계(기술 · 서브미션)로 넘어가면 새 무대로 바뀐다. 같은 단계 안에서 바꾸면 무대 안에서 옮겨 간다.
                .id(store.settingType)
                .transition(cardSwapTransition)
            } else {
                // 아무것도 안 골랐을 때 — '선택하기'를 누르면 고르지 않고 아래 줄만 강조한다(QA A6-5)
                EmptySelectionCard(category: store.settingType.title, beltRank: store.beltRank, onTap: highlightLine)
                .transition(cardSwapTransition)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: StageMetrics.cardSize.height)
        .scaleEffect(scale)
        .frame(height: StageMetrics.cardSize.height * scale)
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named(CardSwapGeometry.space))
        } action: { frame in
            swapGeometry.cardFrame = frame
        }
    }

    // MARK: - Card Swap

    /// 새 카드는 누른 칸 자리에서 그 칸 크기로 출발해 커지며 제자리로 떠오르고,
    /// 이전 카드는 제자리에서 조금 줄며 사라진다. 동작 줄이기를 켰으면 겹쳐 바뀌기만 한다.
    private var cardSwapTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let start = swapGeometry.start
        return .asymmetric(
            insertion: .modifier(
                active: CardRiseEffect(offset: start.offset, scale: start.scale, opacity: 0),
                identity: .settled
            ),
            removal: .modifier(
                active: CardRiseEffect(offset: .zero, scale: StageMetrics.outgoingScale, opacity: 0),
                identity: .settled
            )
        )
    }

    /// 아래 줄에서 카드를 눌렀을 때. `nil`은 '없음'.
    /// 고른 카드를 다시 누르면 아무 일도 없다 — 연타에 고른 것이 풀리지 않게, 풀기는 '없음'으로만(QA A6-5).
    private func styleTapped(_ style: (any StyleSelectable)?) {
        endLineHighlight()
        let current = store.selectedFavoriteStyle
        guard current?.id != style?.id else { return }
        // 빈 카드에서 처음 고르면 멀리서 세 바퀴 돌지 않고, 고른 칸에서 떠올라 한 바퀴 돈다
        if current == nil { revealedType = store.settingType }
        let action: MyStyleSettingFeature.Action = style.map { .view(.styleCardTapped($0)) } ?? .view(.noneCardTapped)
        guard !reduceMotion else {
            store.send(action, animation: StageMetrics.reducedSwapAnimation)
            return
        }
        // 무대가 이미 있고 다른 카드로 바꿀 때 — 무대는 스스로 옮겨 가므로 화면 전체를 애니메이션 묶음으로 다시 그리지 않는다.
        // 묶음 안에서 매 프레임 그리는 무대 · 아래 줄 배치까지 한꺼번에 움직여 넘기는 첫 프레임이 멈칫했다.
        // 아래 줄은 고른 값에 붙인 애니메이션(selectedStylesPreview)으로 전처럼 움직인다.
        if current != nil, style != nil {
            store.send(action)
            return
        }
        swapGeometry.aim(at: CardSwapGeometry.slotKey(for: style), cardSize: StageMetrics.cardSize)
        store.send(action, animation: StageMetrics.swapAnimation)
    }

    /// 아래 고르는 줄을 잠깐 밝히고 키운다. 연타하면 처음부터 다시 1.2초를 잰다.
    /// 동작 줄이기를 켰으면 크기는 그대로 두고 밝기만 바꾼다.
    private func highlightLine() {
        guard !store.isSaving else { return }
        lineHighlightTask?.cancel()
        withAnimation(StageMetrics.highlightOn) { lineHighlight = true }
        lineHighlightTask = Task {
            try? await Task.sleep(for: StageMetrics.highlightHold)
            guard !Task.isCancelled else { return }
            withAnimation(StageMetrics.highlightOff) { lineHighlight = false }
        }
        // VoiceOver 사용자는 밝아지는 줄을 볼 수 없으니 말로 알린다
        AccessibilityNotification.Announcement("아래 줄에서 카드를 골라 주세요").post()
    }

    /// 강조를 바로 끝낸다 — 강조 중에 카드를 고르면 고른 카드가 다른 카드와 구분되게
    private func endLineHighlight() {
        lineHighlightTask?.cancel()
        lineHighlightTask = nil
        guard lineHighlight else { return }
        withAnimation(StageMetrics.highlightOff) { lineHighlight = false }
    }

    /// 아래 줄 카드의 밝기 — 고른 카드와 강조하는 동안의 줄은 밝다
    private func lineCardOpacity(isSelected: Bool) -> Double {
        isSelected || lineHighlight ? 1 : CardMetrics.dimmedOpacity
    }

    private var completeButton: some View {
        VStack(spacing: 0) {
            CTAButton(
                title: "\(store.settingType.title) 설정 완료",
                type: .blue,
                style: .rounded,
                height: 51,
                action: {
                    store.send(.view(.completeButtonTapped))
                }
            )
            .disabled(store.isSaving)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }
    
    private var backButton: some View {
        Button(action: { store.send(.view(.backButtonTapped)) }) {
            ZStack {
                // 라운드 배경
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.primitive.coolGray.cg50)
                
                Assets.Common.Icon.arrowLeft.swiftUIImage
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .foregroundStyle(Color.primitive.coolGray.cg700)
            }
            .frame(width: 36, height: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("뒤로 가기")
        .disabled(store.isSaving)
    }
    
    private var resetButton: some View {
        Button {
            store.send(.view(.resetButtonTapped))
        } label: {
            // 툴바가 정해 주는 폭이 글자보다 좁아 '나중에 ...'로 잘렸다(#471). 글자 폭만큼은 차지하게 한다
            // 다른 화면의 미루기 버튼(알림 · 벨트 묻기 · 업데이트)과 같은 말로 쓴다(QA A7-13)
            Text("나중에")
                .font(Font.pretendard.buttonS)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 13)
                .frame(height: 32)
                .background(StageMetrics.laterBackground, in: Capsule())
                .overlay(Capsule().strokeBorder(StageMetrics.laterBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(store.isSaving)
    }
    
    // MARK: - Selected Styles Preview
    
    private var selectedStylesPreview: some View {
        // 컨테이너: 120 높이 고정, 좌우 여백 없음
        GeometryReader { geometry in
            VStack(spacing: 0) {
                Spacer()
                if needsScrolling(containerWidth: geometry.size.width) {
                    // 스크롤이 필요한 경우: ScrollView 사용
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .bottom, spacing: CardMetrics.Spacing.horizontal) {
                            // "없음" 카드 (첫 번째)
                            NoneStyleCard(isSelected: store.selectedFavoriteStyle == nil)
                                .cardSwapSlot(CardSwapGeometry.slotKey(for: nil), in: swapGeometry)
                                .opacity(lineCardOpacity(isSelected: store.selectedFavoriteStyle == nil))
                                .onTapGesture {
                                    // 고른 것을 해제
                                    noneCardTapped()
                                }
                                .smallCardAccessibility(label: "없음", isSelected: store.selectedFavoriteStyle == nil) {
                                    noneCardTapped()
                                }
                            
                            // 나머지 스타일 카드들
                            ForEach(store.availableStyles, id: \.id) { style in
                                SmallStyleCard(
                                    style: style,
                                    label: style.shortTitle,
                                    isSelected: isStyleSelected(style)
                                )
                                .cardSwapSlot(style.id, in: swapGeometry)
                                .opacity(lineCardOpacity(isSelected: isStyleSelected(style)))
                                .onTapGesture {
                                    styleTapped(style)
                                }
                                .smallCardAccessibility(label: style.tabTitle, isSelected: isStyleSelected(style)) {
                                    styleTapped(style)
                                }
                            }
                        }
                        .padding(.horizontal, CardMetrics.Spacing.containerPadding)
                        .padding(.bottom, 16)
                    }
                } else {
                    // 스크롤이 필요 없는 경우: 가운데 정렬된 HStack
                    HStack(alignment: .bottom, spacing: CardMetrics.Spacing.horizontal) {
                        // "없음" 카드 (첫 번째)
                        NoneStyleCard(isSelected: store.selectedFavoriteStyle == nil)
                            .cardSwapSlot(CardSwapGeometry.slotKey(for: nil), in: swapGeometry)
                            .opacity(lineCardOpacity(isSelected: store.selectedFavoriteStyle == nil))
                            .onTapGesture {
                                // 고른 것을 해제
                                noneCardTapped()
                            }
                            .smallCardAccessibility(label: "없음", isSelected: store.selectedFavoriteStyle == nil) {
                                noneCardTapped()
                            }
                        
                        // 나머지 스타일 카드들
                        ForEach(store.availableStyles, id: \.id) { style in
                            SmallStyleCard(
                                style: style,
                                label: style.shortTitle,
                                isSelected: isStyleSelected(style)
                            )
                            .cardSwapSlot(style.id, in: swapGeometry)
                            .opacity(lineCardOpacity(isSelected: isStyleSelected(style)))
                            .onTapGesture {
                                styleTapped(style)
                            }
                            .smallCardAccessibility(label: style.tabTitle, isSelected: isStyleSelected(style)) {
                                styleTapped(style)
                            }
                        }
                    }
                    .padding(.bottom, 16)
                    .frame(maxWidth: .infinity) // 전체 너비 사용
                }
            }
            .frame(height: StageMetrics.lineHeight)  // 컨테이너 높이 120 고정
            .frame(maxWidth: .infinity)  // 컨테이너 좌우 여백 없음
            .scaleEffect(lineHighlight && !reduceMotion ? CardMetrics.highlightScale : 1, anchor: .bottom)
        }
        .frame(height: StageMetrics.lineHeight)  // GeometryReader에 높이 제약 설정
        // 고른 칸이 커지고 밝아지며 옆 칸이 비켜나는 움직임 — 카드를 바꿀 땐 묶음 없이 보내므로(styleTapped) 여기서 붙인다
        .animation(reduceMotion ? StageMetrics.reducedSwapAnimation : StageMetrics.swapAnimation, value: store.selectedFavoriteStyle?.id)
    }
    
    /// 스크롤이 필요한지 계산
    private func needsScrolling(containerWidth: CGFloat) -> Bool {
        // "없음" 카드 + 나머지 스타일 카드들
        let totalCardCount = store.availableStyles.count + 1
        
        // 선택된 카드 1개 + 선택 안된 카드 (totalCardCount - 1)개
        let totalCardsWidth = CardMetrics.Size.selectedWidth
            + (CardMetrics.Size.unselectedWidth * CGFloat(totalCardCount - 1))
        let totalSpacingWidth = CGFloat(max(0, totalCardCount - 1)) * CardMetrics.Spacing.horizontal
        let horizontalPadding = CardMetrics.Spacing.containerPadding * 2
        let totalWidth = totalCardsWidth + totalSpacingWidth + horizontalPadding
        
        return totalWidth > containerWidth
    }
    
    private func isStyleSelected(_ style: any StyleSelectable) -> Bool {
        store.selectedFavoriteStyle?.id == style.id
    }

    /// '없음' 카드 — 고른 것을 푼다
    private func noneCardTapped() {
        styleTapped(nil)
    }
}

// MARK: - Accessibility

private extension View {
    /// 아래 줄 카드 — 보이는 글자는 줄임말("조르")이라 온이름으로 읽고, 고른 카드는 선택됨으로 알린다.
    func smallCardAccessibility(label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { action() }
    }
}

// MARK: - Card Swap

/// 카드를 바꿀 때 새 카드의 출발점을 잰다 — 큰 카드와 아래 줄 칸의 자리를 같은 기준(`space`)으로 기억한다.
///
/// 칸 자리는 가로로 넘기거나 강조할 때도 바뀌어, 화면을 다시 그리지 않게 관찰하지 않는 객체에 둔다.
/// 출발점은 누르는 순간에 정하고, 고른 값이 바뀌어 새 카드가 그려질 때 읽는다.
private final class CardSwapGeometry {
    struct Start {
        /// 큰 카드 가운데에서 누른 칸 가운데까지(큰 카드를 줄이기 전 크기 기준)
        var offset: CGSize = .zero
        /// 누른 칸 폭에 맞춘 크기. 칸 자리를 아직 못 쟀으면 제자리에서 살짝 커지며 나타난다.
        var scale: CGFloat = 0.9
    }

    static let space = "cardSwapStage"
    private static let noneKey = "none"

    var cardFrame: CGRect = .zero
    var slotFrames: [String: CGRect] = [:]
    private(set) var start = Start()

    static func slotKey(for style: (any StyleSelectable)?) -> String {
        style?.id ?? noneKey
    }

    /// 누른 칸에서 출발하게 한다. 키 낮은 화면은 큰 카드를 줄여 그리므로(`cardScale`) 줄인 비율만큼 되돌려 잰다.
    func aim(at key: String, cardSize: CGSize) {
        guard let slot = slotFrames[key], cardFrame.height > 0 else {
            start = Start()
            return
        }
        let stageScale = cardFrame.height / cardSize.height
        start = Start(
            offset: CGSize(
                width: (slot.midX - cardFrame.midX) / stageScale,
                height: (slot.midY - cardFrame.midY) / stageScale
            ),
            scale: slot.width / (cardSize.width * stageScale)
        )
    }
}

/// 카드를 바꿀 때의 자리 · 크기 · 투명도. 크기를 먼저 바꾸고 옮겨, 옮기는 거리는 크기에 따라 줄지 않는다.
private struct CardRiseEffect: ViewModifier {
    let offset: CGSize
    let scale: CGFloat
    let opacity: Double

    static let settled = CardRiseEffect(offset: .zero, scale: 1, opacity: 1)

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .offset(offset)
            .opacity(opacity)
    }
}

private extension View {
    /// 아래 줄 칸의 자리를 잰다 — 이 칸을 누르면 새 카드가 여기서 떠오른다
    func cardSwapSlot(_ key: String, in geometry: CardSwapGeometry) -> some View {
        onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named(CardSwapGeometry.space))
        } action: { frame in
            geometry.slotFrames[key] = frame
        }
    }
}

// MARK: - Card Components
// ℹ️ 모든 카드 컴포넌트들이 별도 파일로 분리됨:
// - VelvetCardStage.swift (카드 회전 무대 · 홀로그램 바탕)
// - VelvetCard.swift (3D 카드 · 앞면 · 뒷면 · 조명)
// - SmallStyleCard.swift (미리보기 작은 카드)
// - NoneStyleCard.swift ("없음" 카드)
// - EmptySelectionCard.swift (초기 선택 카드)

// MARK: - Preview

#Preview {
    NavigationStack {
        MyStyleSettingView(
            store: Store(
                initialState: MyStyleSettingFeature.State(settingType: .position)
            ) {
                MyStyleSettingFeature()
            }
        )
    }
}
