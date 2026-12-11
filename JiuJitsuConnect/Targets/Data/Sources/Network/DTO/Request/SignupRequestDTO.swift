//
//  SignupRequestDTO.swift
//  Data
//
//  Created by suni on 11/2/25.
//

import Foundation

struct SignupRequestDTO: Encodable, Sendable {
    let nickname: String
    let isMarketingAgreed: Bool
    // 약관 동의 기록(#563 P0-4, backend#371)
    let termsVersion: String
    let privacyPolicyVersion: String
    let ageConfirmed: Bool
}
