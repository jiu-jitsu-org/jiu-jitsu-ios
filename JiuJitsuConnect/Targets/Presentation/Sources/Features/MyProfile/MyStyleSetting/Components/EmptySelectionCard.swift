//
//  EmptySelectionCard.swift
//  Presentation
//
//  Created by suni on 3/14/26.
//

import SwiftUI
import DesignSystem

/// 스타일 선택 전 기본 상태 카드
///
/// 사용자가 아직 스타일을 선택하지 않았을 때 표시되는 큰 카드입니다.
/// "+" 아이콘과 "선택하기" 텍스트를 표시하고, 누르면 `onTap`을 부릅니다.
/// 누른다고 고르지는 않습니다 — 화면이 아래 고르는 줄을 잠깐 강조합니다(QA A6-5).
struct EmptySelectionCard: View {
    let onTap: () -> Void
    
    // MARK: - Body

    var body: some View {
        ZStack {
            // 배경 - 점선 테두리와 어두운 배경
            RoundedRectangle(cornerRadius: StyleCardMetrics.cornerRadius)
                .fill(Color.primitive.coolGray.cg900)

            RoundedRectangle(cornerRadius: StyleCardMetrics.cornerRadius)
                .strokeBorder(
                    style: StrokeStyle(lineWidth: 2, dash: [8, 8])
                )
                .foregroundColor(Color.primitive.coolGray.cg200)

            // + 아이콘을 중앙에 배치
            VStack(spacing: 0) {
                // + 아이콘 (배경 원 없이)
                Text("+")
                    .font(Font.cookieRun.custom(weight: .black, size: 80))
                    .foregroundColor(Color.primitive.coolGray.cg100)

                // "선택하기" 텍스트
                Text("선택하기")
                    .font(Font.cookieRun.custom(weight: .black, size: 20))
                    .foregroundColor(Color.primitive.coolGray.cg100)
                    .frame(height: 27)
                    .padding(.top, -5)
            }
            .offset(y: -13.5)
        }
        .frame(width: StyleCardMetrics.size.width, height: StyleCardMetrics.size.height)
        .cornerRadius(StyleCardMetrics.cornerRadius)
        // '선택하기'라고 쓴 카드라 누르면 고르는 곳(아래 줄)을 알려 준다(QA A6-5)
        .contentShape(RoundedRectangle(cornerRadius: StyleCardMetrics.cornerRadius))
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("선택하기")
        .accessibilityHint("아래 줄에서 카드를 골라요")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onTap() }
    }
}

// MARK: - Preview

#Preview("EmptySelectionCard - Default") {
    EmptySelectionCard(onTap: {})
        .padding()
        .background(Color.component.background.default)
}

#Preview("EmptySelectionCard - Interactive") {
    struct InteractivePreview: View {
        @State private var tapCount = 0
        
        var body: some View {
            VStack(spacing: 20) {
                Text("탭 횟수: \(tapCount)")
                    .font(.pretendard.bodyM)
                
                EmptySelectionCard {
                    tapCount += 1
                }
            }
            .padding()
            .background(Color.component.background.default)
        }
    }
    
    return InteractivePreview()
}

#Preview("EmptySelectionCard - In Context") {
    // 실제 화면에서 어떻게 보이는지
    ZStack {
        Color.component.background.default
            .ignoresSafeArea()
        
        VStack(spacing: 30) {
            Text("스타일 선택")
                .font(.pretendard.display1)
            
            EmptySelectionCard(onTap: {})
            
            Text("위 카드를 탭하여 스타일을 선택하세요")
                .font(.pretendard.bodyS)
                .foregroundColor(.primitive.coolGray.cg500)
        }
        .padding()
    }
}
