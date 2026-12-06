//
//  MyProfileStyleComponents.swift
//  Presentation
//
//  Created by suni on 3/21/26.
//

import SwiftUI
import DesignSystem
import Domain

// MARK: - MyProfileStyleSectionView

/// 최애 기술 섹션 (포지션 · 기술 · 서브미션 최애 한 장씩)
///
/// 제목은 '최애 기술'이다(#199). '최애 스타일'은 무엇을 말하는지 애매하다는 피드백이 있어,
/// 포지션·서브미션까지 넓게 '기술'로 묶어 부른다.
///
/// 처음에는 무엇을 골랐는지 안 보이게 뒤집힌 채 포개져 있고, 누르면 펼쳐지며 앞면이 나온다.
/// 포개진 동안은 맨 위 카드가 뒤집힐 듯 들썩여 눌러 볼 수 있다고 알린다(#495). 한 번 펼쳐 본 뒤로는 하지 않는다.
/// 특기는 자기 평가라 입력 부담이 커서 최애만 보여 준다(#118). 남이 보는 프로필도 같은 모양을 쓴다.
public struct MyProfileStyleSectionView: View {
    let favoritePosition: (any StyleSelectable)?
    let favoriteTechnique: (any StyleSelectable)?
    let favoriteSubmission: (any StyleSelectable)?
    /// 앞면 캐릭터가 맬 띠
    let beltRank: BeltRank?

    /// 펼친 카드를 눌러 수정한다. `nil`이면 읽기 전용(남이 보는 프로필)이라 다시 누르면 덮인다.
    let onStyleCardTapped: ((MyStyleSettingType) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOpen = false
    @State private var width: CGFloat = 0
    /// 맨 위 카드가 들썩이는 중인지
    @State private var isHinting = false
    /// 포갠 카드를 눌러 펼친 시각
    @State private var openedAt: Date?
    /// 한 번이라도 펼쳐 봤으면 더는 들썩이지 않는다
    @AppStorage("favoriteStyleCardsOpened") private var hasOpenedBefore = false

    public init(
        favoritePosition: (any StyleSelectable)?,
        favoriteTechnique: (any StyleSelectable)?,
        favoriteSubmission: (any StyleSelectable)?,
        beltRank: BeltRank?,
        onStyleCardTapped: ((MyStyleSettingType) -> Void)?
    ) {
        self.favoritePosition = favoritePosition
        self.favoriteTechnique = favoriteTechnique
        self.favoriteSubmission = favoriteSubmission
        self.beltRank = beltRank
        self.onStyleCardTapped = onStyleCardTapped
    }

    private struct Item {
        let type: MyStyleSettingType
        let style: (any StyleSelectable)?
    }

    private enum Metrics {
        static let spacing: CGFloat = 8
        /// 시안 카드 비율 (가로 ÷ 세로)
        static let cardRatio: CGFloat = 827.0 / 972.0
        /// 포갰을 때 — 카드 폭에 견준 가운데 자리, 아래로 내린 길이, 기울기
        static let pileCenterX: [CGFloat] = [0.58, 1.21, 1.84]
        static let pileOffsetY: [CGFloat] = [0, 0.085, 0]
        static let pileAngle: [Double] = [-21, 7.5, -21]
        /// 포갠 카드는 기울어 위아래로 더 나온다
        static let pileHeightRatio: CGFloat = 1.22
        static let flipAngle: Double = 180
        /// 펼친 직후 이만큼은 누름을 받지 않는다 — 펼쳐지는 동안의 두 번째 탭이 펼친 배치의 다른 카드로 가지 않게
        static let tapGuardAfterOpen: TimeInterval = 0.6

        /// 들썩일 때 — 옆면(90도)까지는 가지 않아 앞면은 보이지 않는다
        static let hintAngle: Double = 132
        static let hintLift: CGFloat = 0.06
        static let hintTilt: Double = 3
        static let hintScale: CGFloat = 1.04
        static let hintFirstDelay: Duration = .milliseconds(900)
        static let hintHold: Duration = .milliseconds(380)
        static let hintInterval: Duration = .seconds(4)
    }

    private var items: [Item] {
        [
            Item(type: .position, style: favoritePosition),
            Item(type: .technique, style: favoriteTechnique),
            Item(type: .submission, style: favoriteSubmission)
        ]
    }

    /// 하나도 안 골랐으면 숨길 것이 없어 펼친 채로 둔다.
    private var showsOpen: Bool {
        isOpen || items.allSatisfy { $0.style == nil }
    }

    private var cardWidth: CGFloat {
        max(0, (width - Metrics.spacing * 2) / 3)
    }

    private var cardHeight: CGFloat {
        cardWidth / Metrics.cardRatio
    }

    private var stageHeight: CGFloat {
        showsOpen ? cardHeight : cardHeight * Metrics.pileHeightRatio
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("최애 기술")
                .font(.pretendard.title3)
                .foregroundStyle(Color.component.sectionHeader.title)

            ZStack(alignment: .topLeading) {
                ForEach(Array(items.enumerated()), id: \.element.type) { index, item in
                    card(item, at: index)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: stageHeight, alignment: .topLeading)
            // 누를 때만 움직인다. 프로필이 늦게 불러와져 빈 칸에서 채워질 때는 그 자리에서 바로 덮인다.
            .animation(spreadAnimation(at: 0), value: isOpen)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .task(id: hintsActive) { await playHints() }
        }
    }

    private func card(_ item: Item, at index: Int) -> some View {
        let lifted = isHinting && index == hintedIndex

        return Button {
            cardTapped(item.type)
        } label: {
            VelvetFlipCard(
                angle: showsOpen ? 0 : (lifted ? Metrics.hintAngle : Metrics.flipAngle),
                size: CGSize(width: cardWidth, height: cardHeight),
                beltRank: beltRank
            ) {
                FavoriteStyleCardFront(
                    category: item.type.title,
                    style: item.style,
                    beltRank: beltRank,
                    isEditable: onStyleCardTapped != nil
                )
                .frame(width: cardWidth, height: cardHeight)
            } back: {
                FavoriteStyleCardBack(category: item.type.title)
                    .frame(width: cardWidth, height: cardHeight)
            }
            .animation(flipAnimation(at: index), value: isOpen)
            .contentShape(RoundedRectangle(cornerRadius: FavoriteStyleCardMetrics.cornerRadius))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel(for: item))
        .accessibilityHint(accessibilityHint)
        // 눌러도 아무 일 없는 카드는 버튼으로 읽지 않는다
        .accessibilityRemoveTraits(isInert ? .isButton : [])
        .rotationEffect(.degrees(showsOpen ? 0 : Metrics.pileAngle[index] + (lifted ? Metrics.hintTilt : 0)))
        .scaleEffect(lifted ? Metrics.hintScale : 1)
        .position(center(at: index))
        .offset(y: lifted ? -cardHeight * Metrics.hintLift : 0)
        .animation(spreadAnimation(at: index), value: isOpen)
    }

    private func center(at index: Int) -> CGPoint {
        if showsOpen {
            return CGPoint(
                x: cardWidth / 2 + CGFloat(index) * (cardWidth + Metrics.spacing),
                y: cardHeight / 2
            )
        }
        return CGPoint(
            x: cardWidth * Metrics.pileCenterX[index],
            y: cardHeight * (Metrics.pileHeightRatio / 2 + Metrics.pileOffsetY[index] - 0.04)
        )
    }

    private func cardTapped(_ type: MyStyleSettingType) {
        guard showsOpen else {
            isHinting = false
            hasOpenedBefore = true
            isOpen = true
            openedAt = .now
            return
        }
        // 누르는 자리는 펼친 배치로 바로 바뀌어, 빠른 두 번째 탭이 엉뚱한 카드(포갠 맨 위 자리 = 펼친 가운데)를 연다.
        if let openedAt, Date.now.timeIntervalSince(openedAt) < Metrics.tapGuardAfterOpen {
            return
        }
        if let onStyleCardTapped {
            // 다 빈 채로 펼쳐져 있다가 하나를 고르고 돌아와도 다시 덮이지 않게 한다.
            isOpen = true
            onStyleCardTapped(type)
        } else {
            isOpen = false
        }
    }

    /// 남이 보는 프로필에서 셋 다 비었으면 늘 펼친 채라 덮이지도 않아, 눌러도 아무 일이 없다.
    private var isInert: Bool {
        onStyleCardTapped == nil && items.allSatisfy { $0.style == nil }
    }

    private var accessibilityHint: String {
        guard !isInert else { return "" }
        guard showsOpen else { return "세 장을 펼쳐요" }
        return onStyleCardTapped == nil ? "다시 덮어요" : "고르는 화면으로 가요"
    }

    private func accessibilityLabel(for item: Item) -> String {
        guard showsOpen else { return "최애 \(item.type.title) 카드, 뒤집혀 있음" }
        // 화면 글자와 같게 — 내 프로필의 빈 칸은 '선택하기', 남의 프로필은 '없음'
        let emptyTitle = onStyleCardTapped == nil ? "없음" : "아직 안 골랐어요, 선택하기"
        return "최애 \(item.type.title), \(item.style?.tabTitle ?? emptyTitle)"
    }

    // MARK: - Hint

    /// 맨 위(마지막에 그려지는) 카드
    private var hintedIndex: Int { items.count - 1 }

    private var hintsActive: Bool {
        !showsOpen && !reduceMotion && !hasOpenedBefore
    }

    /// 포개진 동안 처음 한 번, 그 뒤로 몇 초마다 맨 위 카드가 뒤집힐 듯 들썩인다.
    private func playHints() async {
        guard hintsActive else {
            isHinting = false
            return
        }
        try? await Task.sleep(for: Metrics.hintFirstDelay)
        while !Task.isCancelled {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) { isHinting = true }
            try? await Task.sleep(for: Metrics.hintHold)
            withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { isHinting = false }
            try? await Task.sleep(for: Metrics.hintInterval)
        }
    }

    // MARK: - Animation

    /// 맨 위(오른쪽) 카드부터 미끄러지듯 자리를 잡는다.
    private func spreadAnimation(at index: Int) -> Animation? {
        guard !reduceMotion else { return nil }
        return .spring(response: 0.5, dampingFraction: 0.78).delay(Double(2 - index) * 0.05)
    }

    /// 펼쳐지는 동안 왼쪽부터 차례로 뒤집힌다.
    private func flipAnimation(at index: Int) -> Animation? {
        guard !reduceMotion else { return nil }
        return .spring(response: 0.55, dampingFraction: 0.75).delay(0.1 + Double(index) * 0.1)
    }
}

// MARK: - FavoriteStyleCard

private enum FavoriteStyleCardMetrics {
    static let cornerRadius: CGFloat = 18
    /// 그림 · 안쪽 테두리를 카드 끝에서 띄우는 거리
    static let inset: CGFloat = 4
    /// 그림 아래 분류 · 이름 칸 높이(고정)
    static let labelHeight: CGFloat = 36
}

/// 설정 화면 큰 카드처럼 띠 색 두께를 가진 채 세로축으로 돈다(#531).
/// 작은 카드라 조명 · 테두리 빛은 끄고 납작하게 둔다 — 뒤집힐 때 두께만 보인다.
///
/// 각도를 애니메이션 값으로 받아, 도는 도중 정확히 옆면을 지날 때 보이는 면을 바꾼다.
private struct VelvetFlipCard<Front: View, Back: View>: View, Animatable {
    /// 0 = 앞면, 180 = 뒷면
    var angle: Double
    let size: CGSize
    let beltRank: BeltRank?
    @ViewBuilder let front: Front
    @ViewBuilder let back: Back

    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        // 큰 카드(250pt)와 같은 비율로 두께 · 원근을 줄인다
        let unit = size.width / StyleCardMetrics.size.width
        VelvetCard3D(
            size: size,
            cornerRadius: FavoriteStyleCardMetrics.cornerRadius,
            thickness: max(1.5, StyleCardMetrics.thickness * unit),
            edge: (beltRank ?? .white).velvet.edge,
            space: VelvetSpace(rotation: angle, perspective: max(1, 1100 * unit)),
            lighting: 0
        ) {
            front
        } back: {
            back
        }
    }
}

/// 뒷면 — 큰 카드 뒷면처럼 먹색 바탕에 로고와 분류만. 무엇을 골랐는지는 적지 않는다.
private struct FavoriteStyleCardBack: View {
    let category: String

    var body: some View {
        ZStack {
            Color(hex: "#232323")

            RoundedRectangle(cornerRadius: FavoriteStyleCardMetrics.cornerRadius - FavoriteStyleCardMetrics.inset)
                .strokeBorder(Color.white.opacity(0.17), lineWidth: 1)
                .padding(FavoriteStyleCardMetrics.inset + 1)

            VStack(spacing: 7) {
                Assets.Splash.logo.swiftUIImage
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 40)
                    .foregroundStyle(Color(hex: "#A8A8A8"))

                // 먹색 위에서도 읽히게 흐리지 않는다(QA A6-10)
                Text(category)
                    .font(.pretendard.custom(weight: .medium, size: 11))
                    .foregroundStyle(Color.white)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: FavoriteStyleCardMetrics.cornerRadius))
    }
}

/// 앞면 — 설정 화면 큰 카드처럼 흰 카드 위에 내 띠 벨벳 그림, 아래 분류 · 이름
private struct FavoriteStyleCardFront: View {
    let category: String
    let style: (any StyleSelectable)?
    let beltRank: BeltRank?
    /// 내 프로필이면 눌러서 고를 수 있다
    let isEditable: Bool

    private var emptyText: String { isEditable ? "선택하기" : "없음" }

    var body: some View {
        Group {
            if let style {
                filled(style)
            } else {
                empty
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: FavoriteStyleCardMetrics.cornerRadius))
    }

    private func filled(_ style: any StyleSelectable) -> some View {
        let belt = beltRank ?? .white

        return VStack(spacing: 0) {
            // 벨벳 그림은 바탕까지 한 장이라 칸을 꽉 채우고 위아래만 잘라 낸다
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay { art(style, belt: belt) }
                .clipShape(RoundedRectangle(cornerRadius: FavoriteStyleCardMetrics.cornerRadius - FavoriteStyleCardMetrics.inset))
                .accessibilityHidden(true)
                .padding(.bottom, 6)

            // 글자 칸 높이를 고정해 세 장의 그림 높이를 똑같이 맞춘다 — 이름 길이에 따라 그림이 늘거나 줄지 않는다
            VStack(spacing: 0) {
                Text(category)
                    .font(.pretendard.custom(weight: .medium, size: 11))
                    .foregroundStyle(Color(hex: "#8D8D8D"))

                // 긴 이름(이스케이프 디펜스)만 글자를 줄이고, 양옆 여백을 남겨 카드 폭을 꽉 채우지 않게 한다
                Text(style.fullTitle.replacingOccurrences(of: "\n", with: " "))
                    .font(.cookieRun.custom(weight: .black, size: 15))
                    .foregroundStyle(Color(hex: "#111111"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 10)
            }
            .frame(height: FavoriteStyleCardMetrics.labelHeight)
        }
        .padding(.horizontal, FavoriteStyleCardMetrics.inset)
        .padding(.top, FavoriteStyleCardMetrics.inset)
        .padding(.bottom, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white)
    }

    /// 캐릭터가 크게 담긴 그림(조르기)은 줄여서 다른 두 장과 크기를 맞춘다.
    /// 줄이면 비는 양옆은 그 띠 그림의 바탕색으로 채우고, 줄인 그림의 양 끝을 부드럽게 녹인다.
    @ViewBuilder
    private func art(_ style: any StyleSelectable, belt: BeltRank) -> some View {
        // 칸 폭이 약 120pt 이하라 작은 판(360px)을 쓴다 — 큰 판을 쓰면 장당 메모리가 4배
        let image = style.velvetArtSmall(belt: belt).swiftUIImage
        let zoom = VelvetPose(style: style)?.compactZoom ?? 1
        if zoom < 1 {
            // 줄이면 비는 양옆은 그 띠 그림의 바탕색으로 채우고, 줄인 그림의 양 끝을 바탕에 녹인다
            belt.velvetArtBackground
                .overlay {
                    image.resizable().scaledToFill()
                        .scaleEffect(zoom)
                        .mask {
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0.08),
                                    .init(color: .black, location: 0.3),
                                    .init(color: .black, location: 0.7),
                                    .init(color: .clear, location: 0.92)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        }
                }
                .clipped()
        } else {
            image.resizable().scaledToFill()
        }
    }

    /// 아직 안 고른 칸 — 고른 카드와 같은 흰 카드에, 그림 자리만 옅은 회색 면으로 비워 둔다.
    /// 아래 분류 · 글자 칸은 고른 카드와 같은 높이 · 자리라 세 장의 글자 줄이 맞는다.
    private var empty: some View {
        VStack(spacing: 0) {
            Color.primitive.coolGray.cg50
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay { emptyMark }
                .clipShape(RoundedRectangle(cornerRadius: FavoriteStyleCardMetrics.cornerRadius - FavoriteStyleCardMetrics.inset))
                .accessibilityHidden(true)
                .padding(.bottom, 6)

            VStack(spacing: 0) {
                Text(category)
                    .font(.pretendard.custom(weight: .medium, size: 11))
                    .foregroundStyle(Color(hex: "#8D8D8D"))

                Text(emptyText)
                    .font(.cookieRun.custom(weight: .black, size: 15))
                    .foregroundStyle(Color(hex: "#111111"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 10)
            }
            .frame(height: FavoriteStyleCardMetrics.labelHeight)
        }
        .padding(.horizontal, FavoriteStyleCardMetrics.inset)
        .padding(.top, FavoriteStyleCardMetrics.inset)
        .padding(.bottom, 9)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white)
    }

    /// 내 프로필은 고를 수 있어 + , 남의 프로필은 고를 수 없어 로고 — 둘 다 회색 면 위에 옅게
    @ViewBuilder
    private var emptyMark: some View {
        if isEditable {
            Text("+")
                .font(.cookieRun.custom(weight: .black, size: 56))
                .foregroundStyle(Color.black.opacity(0.12))
        } else {
            Assets.Splash.logo.swiftUIImage
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 40)
                .foregroundStyle(Color.black.opacity(0.12))
        }
    }
}

// MARK: - EmptyStyleView

/// 스타일 정보가 전혀 없을 때 표시되는 뷰
public struct EmptyStyleView: View {
    // 비로그인 MY(#242)는 등록할 수 없어 버튼 없이 안내와 카드만 보인다.
    var showsRegisterButton: Bool = true
    /// 장식 카드 캐릭터가 맬 띠 — 없으면 파랑 · 검정 · 보라(가운데)를 섞어 보여 준다
    var beltRank: BeltRank?
    let onRegisterStyleTapped: () -> Void

    public var body: some View {
        VStack(spacing: 0) {
            Text("나의 주짓수를 보여 주세요")
                .font(Font.pretendard.title3)
                .foregroundStyle(Color.component.sectionHeader.title)
                .padding(.bottom, 8)

            Text("최애 포지션, 기술 등을 등록해 보세요")
                .font(Font.pretendard.bodyM)
                .foregroundStyle(Color.component.sectionHeader.subTitle)

            if showsRegisterButton {
                Button {
                    onRegisterStyleTapped()
                } label: {
                    AppButtonConfiguration(title: "내 스타일 등록하기", size: .medium)
                }
                .appButtonStyle(.tint, size: .medium, height: 38)
                .padding(.top, 24)
            }

            DecorativeCardsView(beltRank: beltRank)
                .padding(.top, 16)
        }
    }
}

// MARK: - DecorativeCardsView

/// 장식용 최애 기술 카드 더미 — MY 최애 기술 칸과 같은 벨벳 카드(흰 카드 + 내 띠 캐릭터 그림)를 기울여 쌓는다.
/// 띠를 등록했으면 세 장 모두 내 띠, 안 했으면 파랑 · 검정에 가운데 보라를 한 장씩 섞어 보여 준다.
private struct DecorativeCardsView: View {
    let beltRank: BeltRank?

    private enum Metrics {
        static let cardWidth: CGFloat = 118
        /// MY 칸 카드와 같은 비율
        static let cardHeight: CGFloat = cardWidth / (827.0 / 972.0)
        static let height: CGFloat = 282
    }

    var body: some View {
        GeometryReader { geometry in
            let centerX = geometry.size.width / 2

            ZStack {
                ForEach(DecorativeCardConfig.all) { config in
                    decorativeCard(config)
                        .rotationEffect(.degrees(config.rotationDegrees))
                        .position(x: centerX + config.centerX, y: config.centerY)
                }
            }
        }
        .frame(height: Metrics.height)
        // 장식 그림이라 VoiceOver에서는 건너뛴다(그림 이름을 읽지 않게).
        .accessibilityHidden(true)
    }

    private func decorativeCard(_ config: DecorativeCardConfig) -> some View {
        let size = CGSize(width: Metrics.cardWidth, height: Metrics.cardHeight)
        let belt = beltRank ?? config.fallbackBelt
        return VelvetFlipCard(angle: 0, size: size, beltRank: belt) {
            FavoriteStyleCardFront(
                category: config.type.title,
                style: config.style,
                beltRank: belt,
                isEditable: false
            )
            .frame(width: size.width, height: size.height)
        } back: {
            EmptyView()
        }
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }
}

// MARK: - DecorativeCardConfig

/// 장식용 카드 한 장 — 무엇을 그릴지와 놓는 자리(가운데 기준) · 기울기
private struct DecorativeCardConfig: Identifiable {
    let type: MyStyleSettingType
    let style: any StyleSelectable
    let centerX: CGFloat
    let centerY: CGFloat
    let rotationDegrees: Double
    /// 띠를 등록하지 않았을 때 이 카드에 쓰는 띠
    let fallbackBelt: BeltRank

    var id: String { type.title }

    /// 뒤에 깔리는 것부터
    static let all: [DecorativeCardConfig] = [
        DecorativeCardConfig(type: .position, style: PositionType.top, centerX: -96, centerY: 100, rotationDegrees: -14, fallbackBelt: .blue),
        DecorativeCardConfig(type: .technique, style: TechniqueType.escapes, centerX: 96, centerY: 96, rotationDegrees: 12, fallbackBelt: .black),
        DecorativeCardConfig(type: .submission, style: SubmissionType.armLocks, centerX: 4, centerY: 168, rotationDegrees: -4, fallbackBelt: .purple)
    ]
}

// MARK: - Preview

#Preview("MyProfileStyleSectionView - 정보 있음") {
    MyProfileStyleSectionView(
        favoritePosition: PositionType.guard,
        favoriteTechnique: TechniqueType.escapes,
        favoriteSubmission: SubmissionType.armLocks,
        beltRank: .blue,
        onStyleCardTapped: { _ in }
    )
    .padding()
    .background(Color.component.background.default)
}

#Preview("MyProfileStyleSectionView - 일부 정보만") {
    MyProfileStyleSectionView(
        favoritePosition: nil,
        favoriteTechnique: TechniqueType.escapes,
        favoriteSubmission: nil,
        beltRank: nil,
        onStyleCardTapped: { _ in }
    )
    .padding()
    .background(Color.component.background.default)
}

#Preview("EmptyStyleView") {
    EmptyStyleView(
        onRegisterStyleTapped: { }
    )
    .padding()
    .background(Color.component.background.default)
}

private extension VelvetPose {
    /// MY 칸 작은 카드에서 그림을 줄이는 비율 — 캐릭터가 원본에서 크게 담긴 장면만 줄인다
    var compactZoom: CGFloat {
        self == .choke ? 0.84 : 1
    }
}

private extension BeltRank {
    /// 벨벳 그림의 바탕색(넘김 문서) — 줄인 그림의 빈 양옆을 채운다
    var velvetArtBackground: Color {
        pick(Color(hex: "#30364A"), Color(hex: "#1E3A8A"), Color(hex: "#4B2399"), Color(hex: "#4A2A17"), Color(hex: "#5A0C16"))
    }
}
