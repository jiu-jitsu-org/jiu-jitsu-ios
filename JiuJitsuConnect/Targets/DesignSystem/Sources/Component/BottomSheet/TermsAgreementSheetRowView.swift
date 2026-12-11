//
//  TermsAgreementSheetRowView.swift
//  DesignSystem
//
//  Created by suni on 9/30/25.
//

import SwiftUI

public struct TermsAgreementRow: View {
    let title: String
    let typeText: String
    let isChecked: Bool
    let leadingIconColor: Color
    let labelColor: Color
    let typeTextColor: Color
    let followingIconColor: Color
    let showsSeeDetails: Bool
    /// 제목 아래 둘째 줄(예: "(광고성 정보 수신 동의)"). 있으면 줄이 `twoLineHeight`로 높아진다.
    let note: String?

    let onCheckTapped: () -> Void
    let onSeeDetailsTapped: () -> Void

    /// 한 줄 · 두 줄 항목 높이. 약관 시트가 높이를 미리 계산하므로 공개한다.
    public static let oneLineHeight: CGFloat = 40
    public static let twoLineHeight: CGFloat = 56

    public init(title: String, typeText: String, isChecked: Bool, leadingIconColor: Color, labelColor: Color, typeTextColor: Color, followingIconColor: Color, showsSeeDetails: Bool = true, note: String? = nil, onCheckTapped: @escaping () -> Void, onSeeDetailsTapped: @escaping () -> Void) {
        self.title = title
        self.typeText = typeText
        self.isChecked = isChecked
        self.leadingIconColor = leadingIconColor
        self.labelColor = labelColor
        self.typeTextColor = typeTextColor
        self.followingIconColor = followingIconColor
        self.showsSeeDetails = showsSeeDetails
        self.note = note
        self.onCheckTapped = onCheckTapped
        self.onSeeDetailsTapped = onSeeDetailsTapped
    }
    
    public var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 9) {
                Assets.Common.Icon.check.swiftUIImage
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .foregroundStyle(isChecked ? Color.component.bottomSheet.selected.listItem.leadingIcon : Color.component.bottomSheet.unselected.listItem.leadingIcon)
                    .padding(.leading, 8)
                
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 9) {
                        // 약관 문구는 바꿔 줄일 수 없어, 좁은 기기에서는 잘리는 대신 글자를 조금 줄인다(#563).
                        Text(title)
                            .font(Font.pretendard.bodyS)
                            .foregroundStyle(isChecked ? Color.component.bottomSheet.selected.listItem.label : Color.component.bottomSheet.unselected.listItem.label)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        Text(typeText)
                            .font(Font.pretendard.bodyS)
                            .foregroundStyle(typeTextColor)
                            .fixedSize()
                    }

                    if let note {
                        Text(note)
                            .font(Font.pretendard.captionM)
                            .foregroundStyle(Color.component.bottomSheet.unselected.listItem.labelOptional)
                            .lineLimit(1)
                    }
                }
                .padding(.trailing, 8)
            }
            .frame(height: note == nil ? Self.oneLineHeight : Self.twoLineHeight)
            .contentShape(Rectangle())
            .onTapGesture {
                onCheckTapped()
            }
            // 체크 아이콘·제목·필수가 따로 읽히지 않게 한 요소로 묶고, 체크 여부를 선택 상태로 알린다.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([title, note, typeText].compactMap { $0 }.joined(separator: ", "))
            .accessibilityAddTraits(isChecked ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { onCheckTapped() }
            
            Spacer()
            
            // 상세보기 버튼 (전문이 있는 항목만)
            if showsSeeDetails {
                Button(action: {
                    onSeeDetailsTapped()
                }) {
                    Assets.Common.Icon.chevronRight.swiftUIImage
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                        .foregroundStyle(isChecked ? Color.component.bottomSheet.selected.listItem.followingIcon : Color.component.bottomSheet.unselected.listItem.followingIcon)
                }
                .frame(width: 40, height: 40)
                .accessibilityLabel("\(title) 전문 보기")
            }
        }
    }
}
