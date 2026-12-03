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

        func reduce(into state: inout State, action: Action) -> Effect<Action> {
            guard let belt = Self.targetBelt(state), state.appIconBelt != .some(belt) else { return .none }
            state.appIconBelt = .some(belt)
            return .run { [appIconClient] _ in await appIconClient.setBeltIcon(belt) }
        }

        /// 아이콘이 따를 띠. 바깥 nil은 아직 모름 — 스플래시 중이거나 MY 프로필을 아직 못 받았으면 아이콘을 그대로 둔다.
        /// 안쪽 nil은 기본 아이콘(게스트 · 로그인 화면 · 띠를 정하지 않은 회원).
        private static func targetBelt(_ state: State) -> BeltRank?? {
            switch state.destination {
            case let .appTab(appTab)?:
                if appTab.authInfo.isGuest { return .some(nil) }
                guard let profile = appTab.myPage.communityProfile else { return nil }
                return .some(profile.beltRank)
            case .login?:
                return .some(nil)
            case .splash?, nil:
                return nil
            }
        }
    }
}
