//
//  AppFeature+AppIcon.swift
//  Presentation
//
//  홈 화면 앱 아이콘을 내 띠에 맞춘다. 분석 기록(`syncProfileProperties`)처럼 루트에서 상태를 보고,
//  띠를 알게 됐거나 바뀌었을 때만 아이콘을 바꾼다.
//

import ComposableArchitecture
import Domain

extension AppFeature {
    /// 루트 앱 아이콘 리듀서. 화면 흐름에는 끼어들지 않는다.
    struct AppIcon: Reducer {
        typealias State = AppFeature.State
        typealias Action = AppFeature.Action

        @Dependency(\.appIconClient) var appIconClient

        private enum CancelID: Hashable, Sendable {
            case apply
        }

        func reduce(into state: inout State, action: Action) -> Effect<Action> {
            // 못 바꿨으면 '아직 맞추지 않음'으로 되돌려 다음 액션(앱이 다시 앞에 올 때 등)에서 다시 맞춘다.
            // 이 액션 자체에서 바로 다시 시도하면 앱이 뒤에 있는 동안 계속 돌므로 여기서는 멈춘다.
            if case .internal(.appIconApplyFailed) = action {
                state.appIconBelt = nil
                return .none
            }
            switch action {
            case .destination(.presented(.appTab(.internal(.webLogoutCompleted)))),
                 .destination(.presented(.appTab(.myPage(.delegate(.settings(.didWithdrawSuccessfully)))))):
                state.hasSignedOutThisRun = true
            default:
                break
            }
            guard let belt = Self.targetBelt(state), state.appIconBelt != .some(belt) else { return .none }
            state.appIconBelt = .some(belt)
            // 띠가 잇달아 바뀌면 앞선 변경을 취소해 두 변경이 겹치지 않게 한다.
            return .run { [appIconClient] send in
                if await !appIconClient.setBeltIcon(belt) {
                    await send(.internal(.appIconApplyFailed))
                }
            }
            .cancellable(id: CancelID.apply, cancelInFlight: true)
        }

        /// 아이콘이 따를 띠. 바깥 nil은 아직 모름 — 스플래시 중이거나 MY 프로필을 아직 못 받았으면 아이콘을 그대로 둔다.
        /// 안쪽 nil은 기본 아이콘(로그아웃 · 탈퇴 뒤의 게스트 · 로그인 화면, 띠를 정하지 않은 회원).
        /// 앱을 켤 때 거치는 게스트 · 로그인 화면은 아직 모름이다. 여기서 기본으로 바꾸면 회원 프로필이 오자마자
        /// 띠 아이콘으로 되돌아가 iOS 알림이 두 번 뜬다. 로그아웃 없이 세션만 끝나면 띠 아이콘이 남는다.
        private static func targetBelt(_ state: State) -> BeltRank?? {
            switch state.destination {
            case let .appTab(appTab)?:
                if appTab.authInfo.isGuest { return state.hasSignedOutThisRun ? .some(nil) : nil }
                guard let profile = appTab.myPage.communityProfile else { return nil }
                return .some(profile.beltRank)
            case .login?:
                return state.hasSignedOutThisRun ? .some(nil) : nil
            case .splash?, nil:
                return nil
            }
        }
    }
}
