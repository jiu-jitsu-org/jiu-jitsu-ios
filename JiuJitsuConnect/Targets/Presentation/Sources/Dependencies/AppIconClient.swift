//
//  AppIconClient.swift
//  Presentation
//
//  홈 화면 앱 아이콘을 내 띠 색으로 바꾼다. 띠가 없거나 로그아웃 · 탈퇴하면 기본 아이콘이다.
//  아이콘을 바꿀 때마다 iOS가 알림 창을 띄우므로 지금 아이콘과 같으면 바꾸지 않는다.
//  아이콘 이름은 `Project.swift`의 `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`와 앱 에셋의 `AppIcon-*`과 맞춘다.
//

import ComposableArchitecture
import CoreKit
import Domain
import UIKit

public struct AppIconClient: Sendable {
    /// 띠에 맞는 아이콘으로 바꾼다. nil이면 기본 아이콘.
    /// 이미 같은 아이콘이거나 바꿨으면 true. 앱이 앞에 없거나 iOS가 거절해 못 바꿨으면 false — 나중에 다시 시도한다.
    public var setBeltIcon: @Sendable (BeltRank?) async -> Bool

    public init(
        setBeltIcon: @Sendable @escaping (BeltRank?) async -> Bool
    ) {
        self.setBeltIcon = setBeltIcon
    }
}

extension AppIconClient: DependencyKey {
    public static let liveValue = AppIconClient(
        setBeltIcon: { @MainActor belt in
            let application = UIApplication.shared
            let iconName = belt.map(iconName(for:))
            // 대체 아이콘을 못 쓰는 기기는 다시 시도해도 소용없으니 끝난 것으로 본다.
            guard application.supportsAlternateIcons, application.alternateIconName != iconName else { return true }
            // iOS는 앱이 앞에 있을 때만 아이콘을 바꿔 준다.
            guard application.applicationState == .active else { return false }
            do {
                try await application.setAlternateIconName(iconName)
                return true
            } catch {
                Log.trace("앱 아이콘 변경 실패(\(iconName ?? "기본")): \(error)", category: .system, level: .error)
                return false
            }
        }
    )

    public static let testValue = AppIconClient(
        setBeltIcon: unimplemented("AppIconClient.setBeltIcon", placeholder: true)
    )

    public static let previewValue = AppIconClient(
        setBeltIcon: { _ in true }
    )

    private static func iconName(for belt: BeltRank) -> String {
        switch belt {
        case .white: "AppIcon-White"
        case .blue: "AppIcon-Blue"
        case .purple: "AppIcon-Purple"
        case .brown: "AppIcon-Brown"
        case .black: "AppIcon-Black"
        }
    }
}

extension DependencyValues {
    public var appIconClient: AppIconClient {
        get { self[AppIconClient.self] }
        set { self[AppIconClient.self] = newValue }
    }
}
