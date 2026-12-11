//
//  UserMapper.swift
//  Data
//
//  Created by suni on 11/2/25.
//

import Foundation
import Domain

// MARK: - Domain To DTO
extension SignupRequestDTO {
    init(info: SignupInfo) {
        self.nickname = info.nickname
        self.isMarketingAgreed = info.isMarketingAgreed
        self.termsVersion = info.termsVersion
        self.privacyPolicyVersion = info.privacyPolicyVersion
        self.ageConfirmed = info.isAgeConfirmed
    }
}

extension CheckNicknameRequestDTO {
    init(info: CheckNicknameInfo) {
        self.nickname = info.nickname
    }
}

extension AppInfoRequestDTO {
    init(info: AppInfo) {
        self.fcmToken = info.fcmToken
        self.deviceId = info.deviceId
        self.osType = info.osType
        self.osVersion = info.osVersion
    }
}

// MARK: - DTO to Domain
extension SignupResponseDTO {
    func toDomain() -> AuthInfo {
        return AuthInfo(
            accessToken: self.accessToken,
            refreshToken: self.refreshToken,
            tempToken: self.tempToken,
            isNewUser: self.isNewUser,
            userInfo: self.userInfo?.toDomain()
        )
    }
}

extension SignupResponseDTO.UserInfo {
    func toDomain() -> AuthInfo.UserInfo {
        return AuthInfo.UserInfo(
            userId: self.userId,
            email: self.email,
            nickname: self.nickname,
            // BE sentinel "default" → nil 정규화
            profileImageUrl: ProfileImageSentinel.normalize(self.profileImageUrl),
            snsProvider: self.snsProvider,
            deactivatedWithinGrace: self.deactivatedWithinGrace,
            analyticsId: self.analyticsId,
            accountType: self.accountType
        )
    }
}
