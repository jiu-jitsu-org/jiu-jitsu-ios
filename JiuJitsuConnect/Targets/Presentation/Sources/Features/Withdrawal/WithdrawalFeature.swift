//
//  WithdrawalFeature.swift
//  Presentation
//
//  Created by suni on 12/7/25.
//

import ComposableArchitecture
import Foundation
import Domain

/// 탈퇴 확인 화면(#563 P0-6). 무엇이 언제 지워지고 무엇이 남는지 읽고 체크해야 [탈퇴 신청]이 켜진다.
/// 요청은 하지 않는다 — Apple 재인증 · 요청 중 덮개 · 실패 안내는 설정 화면이 맡는다(이 화면은 확인 뒤 닫힌다).
@Reducer
public struct WithdrawalFeature: Sendable {
    public init() {}

    @ObservableState
    public struct State: Equatable, Sendable {
        /// 계정과 개인정보가 삭제되는 날(신청일 + 30일).
        let deletionDate: Date
        /// Apple 회원은 신청 직후 Apple 확인 창이 한 번 더 떠서 미리 알린다(#398).
        let isApple: Bool
        var isConfirmed = false

        public init(deletionDate: Date, isApple: Bool) {
            self.deletionDate = deletionDate
            self.isApple = isApple
        }
    }

    public enum Action: Sendable {
        case view(ViewAction)
        case delegate(DelegateAction)

        public enum ViewAction: Sendable {
            case backButtonTapped
            case confirmToggled
            case withdrawTapped
            case cancelTapped
        }

        public enum DelegateAction: Sendable {
            case confirmed
        }
    }

    @Dependency(\.dismiss) var dismiss

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .view(.backButtonTapped), .view(.cancelTapped):
                return .run { _ in await self.dismiss() }

            case .view(.confirmToggled):
                state.isConfirmed.toggle()
                return .none

            case .view(.withdrawTapped):
                guard state.isConfirmed else { return .none }
                return .send(.delegate(.confirmed))

            case .delegate:
                return .none
            }
        }
    }
}

extension WithdrawalFeature {
    /// 탈퇴 유예 기간. 이 날이 지나면 서버가 계정과 개인정보를 지운다.
    static let gracePeriodDays = 30

    static func deletionDate(from requestedAt: Date) -> Date {
        SeoulDateText.adding(days: gracePeriodDays, to: requestedAt)
    }
}
