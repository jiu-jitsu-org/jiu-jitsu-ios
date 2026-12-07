//
//  EmptySelectionCard.swift
//  Presentation
//
//  Created by suni on 3/14/26.
//

import SwiftUI
import DesignSystem
import Domain

/// 아직 고르지 않았을 때('없음') 가운데에 서는 큰 카드
///
/// 무대의 기술 카드와 같은 벨벳 카드(띠 색 두께 · 조명)의 뒷면 — 아직 뒤집지 않은 카드로 보인다.
/// 나타날 때도 기술 카드처럼 한 바퀴 돌며 뒤쪽 빛이 번쩍인다.
/// 누른다고 고르지는 않는다 — 화면이 아래 고르는 줄을 잠깐 강조한다(QA A6-5).
struct EmptySelectionCard: View {
    let category: String
    let beltRank: BeltRank?
    let onTap: () -> Void

    @State private var angle: Double = -Metrics.spinTurn
    @State private var glow: Double = Metrics.glowFlash
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 무대(`VelvetCardStage`)와 같은 값 — 같은 카드로 보이게
    private enum Metrics {
        static let spinTurn: Double = 360
        static let spinDuration: TimeInterval = 0.95
        static let glowSize = CGSize(width: 420, height: 520)
        static let glowRest: Double = 0.45
        static let glowFlash: Double = 0.85
    }

    private var belt: BeltRank { beltRank ?? .white }

    var body: some View {
        ZStack {
            // 카드 뒤에서 띠 색으로 번지는 빛 — 무대와 같다
            Ellipse()
                .fill(EllipticalGradient(colors: [belt.velvet.glow.opacity(0.4), belt.velvet.glow.opacity(0)]))
                .frame(width: Metrics.glowSize.width, height: Metrics.glowSize.height)
                .opacity(glow)
                .allowsHitTesting(false)

            EmptyCardSpin(angle: angle, category: category, belt: belt)
        }
        .frame(maxWidth: .infinity)
        .frame(height: StyleCardMetrics.size.height)
        // 기술 카드가 골라질 때처럼 한 바퀴 돌며 서고, 빛이 번쩍였다가 가라앉는다
        .onAppear {
            guard !reduceMotion else {
                angle = 0
                glow = Metrics.glowRest
                return
            }
            withAnimation(.timingCurve(0.33, 1, 0.68, 1, duration: Metrics.spinDuration)) { angle = 0 }
            withAnimation(.easeOut(duration: 0.6)) { glow = Metrics.glowRest }
        }
        .contentShape(RoundedRectangle(cornerRadius: StyleCardMetrics.cornerRadius))
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("최애 \(category), 선택하기")
        .accessibilityHint("아래 줄에서 카드를 골라요")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onTap() }
    }
}

/// 각도만 받아 그리는 벨벳 카드 — 각도를 애니메이션으로 이어 그리게 한다
private struct EmptyCardSpin: View, Animatable {
    var angle: Double
    let category: String
    let belt: BeltRank

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        VelvetCard3D(
            size: StyleCardMetrics.size,
            cornerRadius: StyleCardMetrics.cornerRadius,
            thickness: StyleCardMetrics.thickness,
            edge: belt.velvet.edge,
            space: VelvetSpace(rotation: angle, perspective: 1100, originY: -29.5)
        ) {
            EmptyCardFace(category: category)
        } back: {
            EmptyCardFace(category: category)
        }
    }
}

/// 기술 카드 뒷면(`VelvetCardBack`)과 같은 먹색 면 — 분류 · '선택하기' · 가운데 + · 아래 OSS 로고
private struct EmptyCardFace: View {
    let category: String

    var body: some View {
        ZStack(alignment: .top) {
            Color(hex: "#232323")

            RoundedRectangle(cornerRadius: 28)
                .strokeBorder(Color.white.opacity(0.17), lineWidth: 1.5)
                .padding(12)

            Text(category)
                .font(.pretendard.custom(weight: .semiBold, size: 16))
                .foregroundStyle(Color(hex: "#8D8D8D"))
                .frame(height: 16)
                .padding(.top, 44)

            Text("선택하기")
                .font(.cookieRun.custom(weight: .black, size: 30))
                .foregroundStyle(Color.white)
                .padding(.top, 72)

            Text("+")
                .font(.cookieRun.custom(weight: .black, size: 120))
                .foregroundStyle(Color.white.opacity(0.14))
                .frame(maxHeight: .infinity)

            VStack {
                Spacer()
                Assets.Splash.logo.swiftUIImage
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 56, height: 20)
                    .foregroundStyle(Color(hex: "#A8A8A8"))
                    .padding(.bottom, 34)
            }
        }
        .frame(width: StyleCardMetrics.size.width, height: StyleCardMetrics.size.height)
    }
}

// MARK: - Preview

#Preview("EmptySelectionCard - 띠 5색") {
    ScrollView {
        VStack(spacing: 24) {
            ForEach([BeltRank.white, .blue, .purple, .brown, .black], id: \.self) { belt in
                EmptySelectionCard(category: "서브미션", beltRank: belt, onTap: {})
                    .scaleEffect(0.6)
                    .frame(height: 280)
            }
        }
    }
    .background(Color(hex: "#15141B"))
}
