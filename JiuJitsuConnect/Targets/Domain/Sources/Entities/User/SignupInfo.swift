//
//  SignupInfo.swift
//  Domain
//
//  Created by suni on 11/2/25.
//

import Foundation

public struct SignupInfo: Equatable {
    public let tempToken: String
    public let nickname: String
    public let isMarketingAgreed: Bool
    /// 동의한 약관 버전(#563 P0-4). 서버가 회원별 동의 기록으로 남긴다. 둘 중 하나라도 없으면 서버가 기록하지 않는다.
    public let termsVersion: String
    public let privacyPolicyVersion: String
    /// 만 14세 이상 확인. 동의 증빙이라 기본값을 두지 않는다 — 약관 시트를 거친 가입만 채운다.
    public let isAgeConfirmed: Bool

    public init(
        tempToken: String,
        nickname: String,
        isMarketingAgreed: Bool,
        termsVersion: String,
        privacyPolicyVersion: String,
        isAgeConfirmed: Bool
    ) {
        self.tempToken = tempToken
        self.nickname = nickname
        self.isMarketingAgreed = isMarketingAgreed
        self.termsVersion = termsVersion
        self.privacyPolicyVersion = privacyPolicyVersion
        self.isAgeConfirmed = isAgeConfirmed
    }
}
