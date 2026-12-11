//
//  NoticeSettingResponseDTO.swift
//  Data
//

import Foundation
import Domain

struct NoticeSettingResponseDTO: Decodable, Sendable {
    let securityEnabled: Bool
    let serviceEnabled: Bool
    let communityEnabled: Bool
    let marketingEnabled: Bool
    // 관심 대회 마감 알림(#281, backend#193). 서버 기본값은 false.
    // 이 키가 없는 구 서버에서도 알림 설정 화면 전체가 막히지 않게 없으면 꺼짐으로 읽는다.
    let competitionEnabled: Bool?
    // 밸런스 게임 결과 알림(#511, backend#291). 서버 기본값은 켜짐. 이 키가 없는 구 서버에서는 켜짐으로 읽는다.
    let balanceResultEnabled: Bool?
    // 마케팅 정보 알림 수신 동의 · 철회 일시(backend#235, #355). 시간대 없는 서울 시각, 처리 전엔 null.
    let marketingAgreedAt: String?
    let marketingWithdrawnAt: String?

    func toDomain() -> NoticeSetting {
        NoticeSetting(
            securityEnabled: securityEnabled,
            serviceEnabled: serviceEnabled,
            communityEnabled: communityEnabled,
            marketingEnabled: marketingEnabled,
            competitionEnabled: competitionEnabled ?? false,
            balanceResultEnabled: balanceResultEnabled ?? true,
            marketingAgreedAt: ServerDateTimeParser.parse(marketingAgreedAt),
            marketingWithdrawnAt: ServerDateTimeParser.parse(marketingWithdrawnAt)
        )
    }
}
