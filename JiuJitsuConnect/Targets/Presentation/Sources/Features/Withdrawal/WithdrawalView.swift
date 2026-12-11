//
//  WithdrawalView.swift
//  Presentation
//
//  Created by suni on 12/7/25.
//

import SwiftUI
import ComposableArchitecture
import DesignSystem

private enum Style {
    static let headerHeight: CGFloat = 44

    static let horizontalPadding: CGFloat = 20
    static let verticalPadding: CGFloat = 24
}

// MARK: - Withdrawal View
/// 탈퇴 확인(#563 P0-6). 문구는 출시 약관과 같게 둔다.
public struct WithdrawalView: View {
    @Bindable var store: StoreOf<WithdrawalFeature>

    public init(store: StoreOf<WithdrawalFeature>) {
        self.store = store
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerView

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("정말 탈퇴하시겠어요?")
                        .font(Font.pretendard.title2)
                        .foregroundStyle(Color.semantic.text.primary)

                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(notices, id: \.self) { notice in
                            bullet(notice)
                        }
                    }
                    .padding(.top, 20)

                    if store.isApple {
                        // Apple은 신청 직후 확인 창이 한 번 더 뜬다. 예고 없이 뜨면 왜 다시 로그인하는지 몰라 닫게 된다(#398).
                        Text("확인을 위해 Apple 로그인 창이 한 번 더 열려요.")
                            .font(Font.pretendard.captionM)
                            .foregroundStyle(Color.semantic.text.secondary)
                            .padding(.top, 16)
                    }

                    confirmRow
                        .padding(.top, 28)
                }
                .padding(.horizontal, Style.horizontalPadding)
                .padding(.vertical, Style.verticalPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            buttons
                .padding(.horizontal, Style.horizontalPadding)
                .padding(.top, 8)
                .padding(.bottom, 8)
        }
        .background(Color.component.background.default.ignoresSafeArea())
        .navigationBarHidden(true)
    }

    private var notices: [String] {
        let date = SeoulDateText.fullDate(store.deletionDate)
        return [
            "탈퇴를 신청하면 \(WithdrawalFeature.gracePeriodDays)일 뒤인 \(date)에 계정과 개인정보가 삭제돼요.",
            "그 전에 다시 로그인하면 탈퇴가 취소돼요.",
            "작성한 게시글과 댓글은 삭제되지 않고 작성자 표시 없이 남아요. 남기고 싶지 않은 글은 탈퇴 전에 직접 지워 주세요.",
            "탈퇴 후에는 띠, 대회 기록, 메달, 저장한 글을 되살릴 수 없어요."
        ]
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("·")
                .accessibilityHidden(true)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(Font.pretendard.bodyS)
        .foregroundStyle(Color.semantic.text.secondary)
        .accessibilityElement(children: .combine)
    }

    private var confirmRow: some View {
        Button {
            store.send(.view(.confirmToggled))
        } label: {
            HStack(spacing: 9) {
                Assets.Common.Icon.check.swiftUIImage
                    .resizable()
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .foregroundStyle(
                        store.isConfirmed
                            ? Color.component.bottomSheet.selected.listItem.leadingIcon
                            : Color.component.bottomSheet.unselected.listItem.leadingIcon
                    )
                Text("위 내용을 확인했어요")
                    .font(Font.pretendard.bodyM)
                    .foregroundStyle(Color.semantic.text.primary)
                Spacer(minLength: 0)
            }
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // 체크 아이콘이 따로 읽히지 않게 묶고, 체크 여부를 선택 상태로 알린다(약관 줄과 같게).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("위 내용을 확인했어요")
        .accessibilityAddTraits(store.isConfirmed ? [.isButton, .isSelected] : .isButton)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            Button {
                store.send(.view(.cancelTapped))
            } label: {
                AppButtonConfiguration(title: "취소", size: .large)
                    .frame(maxWidth: .infinity)
            }
            .appButtonStyle(.neutral, size: .large, height: 51)

            Button {
                store.send(.view(.withdrawTapped))
            } label: {
                AppButtonConfiguration(title: "탈퇴 신청", size: .large)
                    .frame(maxWidth: .infinity)
            }
            // 빨간 버튼은 꺼짐 색이 없어, 체크 전에는 꺼진 기본 버튼으로 보인다.
            .appButtonStyle(store.isConfirmed ? .destructive : .primary, size: .large, height: 51)
            .disabled(!store.isConfirmed)
        }
    }

    private var headerView: some View {
        HStack {
            Button(action: { store.send(.view(.backButtonTapped)) }) {
                ZStack {
                    Assets.Common.Icon.chevronLeft.swiftUIImage
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                        .foregroundStyle(Color.component.bottomSheet.unselected.listItem.followingIcon)
                }
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("뒤로 가기")

            Spacer()

            Text("회원 탈퇴")
                .font(Font.pretendard.title3)
                .foregroundStyle(Color.component.header.text)

            Spacer()

            Rectangle()
                .fill(.clear)
                .frame(width: 32, height: 32)
        }
        .padding(.horizontal, Style.horizontalPadding)
        .frame(height: Style.headerHeight)
        .background(Color.component.background.default.ignoresSafeArea(edges: .top))
    }
}

#Preview("탈퇴 확인") {
    WithdrawalView(store: Store(initialState: WithdrawalFeature.State(deletionDate: .now.addingTimeInterval(30 * 86_400), isApple: false)) {
        WithdrawalFeature()
    })
}

#Preview("탈퇴 확인 — Apple") {
    WithdrawalView(store: Store(initialState: WithdrawalFeature.State(deletionDate: .now.addingTimeInterval(30 * 86_400), isApple: true)) {
        WithdrawalFeature()
    })
}
