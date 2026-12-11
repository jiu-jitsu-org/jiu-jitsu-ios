//
//  AccountSanction.swift
//  Domain
//
//  정지 · 영구 정지 거절 응답에 실려 오는 제재 내용(#563). 앱이 이유 · 기간 · 이의 제기 기한을 안내하는 데 쓴다.
//

import Foundation

/// 서버 `SanctionReason`. 모르는 값은 `nil`로 읽어 사유 없이 안내한다.
public enum SanctionReason: String, Equatable, Sendable {
    case profanity = "PROFANITY"
    case advertising = "ADVERTISING"
    case obscene = "OBSCENE"
    case provocation = "PROVOCATION"
    case hate = "HATE"
    case other = "OTHER"
}

public struct AccountSanction: Equatable, Sendable {
    /// 정지가 끝나는 때. 영구 정지거나 읽지 못하면 `nil`.
    public let until: Date?
    /// 제재가 시작된 때. 이의 제기 기한(이날부터 7일)의 기준.
    public let startedAt: Date?
    public let reason: SanctionReason?
    /// 사유가 기타일 때 운영자가 적은 사유.
    public let reasonDetail: String?

    public init(until: Date? = nil, startedAt: Date? = nil, reason: SanctionReason? = nil, reasonDetail: String? = nil) {
        self.until = until
        self.startedAt = startedAt
        self.reason = reason
        self.reasonDetail = reasonDetail
    }
}
