//
//  GuestBrowseStorage.swift
//  Data
//

import Foundation

/// 첫 화면에서 '로그인 없이 둘러보기'를 골랐다는 기록 (기기 저장, #526).
///
/// 남아 있으면 다음 실행부터 로그인 화면 없이 게스트로 홈을 연다.
/// Keychain이 아닌 UserDefaults에 둬서 앱을 지우면 같이 지워진다 — 다시 깔면 로그인 화면부터 본다.
public final class GuestBrowseStorage: @unchecked Sendable {
    private static let key = "guest-browse"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func isRemembered() -> Bool {
        defaults.bool(forKey: Self.key)
    }

    public func remember() {
        defaults.set(true, forKey: Self.key)
    }

    public func forget() {
        defaults.removeObject(forKey: Self.key)
    }
}
