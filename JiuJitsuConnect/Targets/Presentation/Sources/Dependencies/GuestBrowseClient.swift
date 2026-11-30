//
//  GuestBrowseClient.swift
//  Presentation
//

import Foundation
import ComposableArchitecture

/// 첫 화면 '로그인 없이 둘러보기' 기록 — 남아 있으면 다음 실행부터 바로 게스트 홈 (#526, 기기 저장)
public struct GuestBrowseClient: Sendable {
    /// 둘러보기를 고른 기록이 있는가
    public var isRemembered: @Sendable () -> Bool
    /// 첫 화면에서 둘러보기를 골랐다고 남긴다
    public var remember: @Sendable () -> Void
    /// 로그인 · 가입 · 로그아웃 · 탈퇴 때 지운다
    public var forget: @Sendable () -> Void

    public init(
        isRemembered: @Sendable @escaping () -> Bool,
        remember: @Sendable @escaping () -> Void,
        forget: @Sendable @escaping () -> Void
    ) {
        self.isRemembered = isRemembered
        self.remember = remember
        self.forget = forget
    }
}

extension GuestBrowseClient: DependencyKey {
    public static let liveValue: Self = .unimplemented

    /// 테스트에서는 기록이 없다 — 지금처럼 로그인 화면부터
    public static let testValue = GuestBrowseClient(
        isRemembered: { false },
        remember: {},
        forget: {}
    )

    public static let previewValue = GuestBrowseClient(
        isRemembered: { false },
        remember: {},
        forget: {}
    )
}

extension DependencyValues {
    public var guestBrowseClient: GuestBrowseClient {
        get { self[GuestBrowseClient.self] }
        set { self[GuestBrowseClient.self] = newValue }
    }
}

extension GuestBrowseClient {
    static let unimplemented: Self = Self(
        isRemembered: {
            fatalError("GuestBrowseClient.isRemembered is not implemented")
        },
        remember: {
            fatalError("GuestBrowseClient.remember is not implemented")
        },
        forget: {
            fatalError("GuestBrowseClient.forget is not implemented")
        }
    )
}
