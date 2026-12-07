//
//  APIErrorResponseDTO.swift
//  Data
//
//  Created by suni on 9/29/25.
//

import Foundation

// 서버가 내려주는 표준 에러 응답 DTO
public struct APIErrorResponseDTO: Decodable, Equatable, Sendable {
    public let success: Bool
    public let code: String
    public let message: String
    /// 정지 계정 거절(U0017)의 `data.suspendedUntil` — 정지가 끝나는 때. 영구 차단이거나 다른 오류면 `nil`.
    /// 서버는 시간대 없는 `LocalDateTime`(서울 시각)으로 준다.
    public let suspendedUntil: String?

    public init(success: Bool, code: String, message: String, suspendedUntil: String? = nil) {
        self.success = success
        self.code = code
        self.message = message
        self.suspendedUntil = suspendedUntil
    }

    private enum CodingKeys: String, CodingKey {
        case success, code, message, data
    }

    private enum DataKeys: String, CodingKey {
        case suspendedUntil
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        success = try container.decode(Bool.self, forKey: .success)
        code = try container.decode(String.self, forKey: .code)
        message = try container.decode(String.self, forKey: .message)
        // `data`는 오류마다 모양이 달라(없음 · null · 객체) 읽지 못해도 오류 코드는 살린다.
        let data = try? container.nestedContainer(keyedBy: DataKeys.self, forKey: .data)
        suspendedUntil = try? data?.decodeIfPresent(String.self, forKey: .suspendedUntil)
    }
}
