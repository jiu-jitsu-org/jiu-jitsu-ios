//
//  APIErrorResponseDTO.swift
//  Data
//
//  Created by suni on 9/29/25.
//

import Foundation
import Domain

// 서버가 내려주는 표준 에러 응답 DTO
public struct APIErrorResponseDTO: Decodable, Equatable, Sendable {
    public let success: Bool
    public let code: String
    public let message: String
    /// 정지 계정 거절(U0017)의 `data.suspendedUntil` — 정지가 끝나는 때. 영구 차단이거나 다른 오류면 `nil`.
    /// 서버는 시간대 없는 `LocalDateTime`(서울 시각)으로 준다.
    public let suspendedUntil: String?
    /// 정지(U0017) · 영구 정지(U0018) 거절의 제재 내용(#563, backend#371). 다른 오류면 `nil`.
    public let sanctionReason: String?
    public let reasonDetail: String?
    public let startedAt: String?

    public init(
        success: Bool,
        code: String,
        message: String,
        suspendedUntil: String? = nil,
        sanctionReason: String? = nil,
        reasonDetail: String? = nil,
        startedAt: String? = nil
    ) {
        self.success = success
        self.code = code
        self.message = message
        self.suspendedUntil = suspendedUntil
        self.sanctionReason = sanctionReason
        self.reasonDetail = reasonDetail
        self.startedAt = startedAt
    }

    private enum CodingKeys: String, CodingKey {
        case success, code, message, data
    }

    private enum DataKeys: String, CodingKey {
        case suspendedUntil, sanctionReason, reasonDetail, startedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        success = try container.decode(Bool.self, forKey: .success)
        code = try container.decode(String.self, forKey: .code)
        message = try container.decode(String.self, forKey: .message)
        // `data`는 오류마다 모양이 달라(없음 · null · 객체) 읽지 못해도 오류 코드는 살린다.
        let data = try? container.nestedContainer(keyedBy: DataKeys.self, forKey: .data)
        suspendedUntil = try? data?.decodeIfPresent(String.self, forKey: .suspendedUntil)
        sanctionReason = try? data?.decodeIfPresent(String.self, forKey: .sanctionReason)
        reasonDetail = try? data?.decodeIfPresent(String.self, forKey: .reasonDetail)
        startedAt = try? data?.decodeIfPresent(String.self, forKey: .startedAt)
    }

    /// 정지 · 영구 정지 거절에 실린 제재 내용. 읽지 못한 값은 `nil`로 둬 화면이 그 문장만 빼고 안내한다.
    var sanction: AccountSanction {
        let detail = reasonDetail?.trimmingCharacters(in: .whitespacesAndNewlines)
        return AccountSanction(
            until: ServerDateTimeParser.parse(suspendedUntil),
            startedAt: ServerDateTimeParser.parse(startedAt),
            reason: sanctionReason.flatMap(SanctionReason.init(rawValue:)),
            reasonDetail: detail?.isEmpty == false ? detail : nil
        )
    }
}
