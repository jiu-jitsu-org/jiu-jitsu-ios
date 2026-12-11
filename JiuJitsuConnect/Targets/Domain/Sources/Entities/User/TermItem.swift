//
//  TermItem.swift
//  Domain
//
//  Created by suni on 10/4/25.
//

import Foundation

public struct TermItem: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let title: String
    public let type: TermType
    public let contentURL: URL? // 상세보기 웹뷰를 위한 URL
    /// 제목 아래 둘째 줄(#563 P0-5, 예: "(광고성 정보 수신 동의)"). 없으면 한 줄.
    public let note: String?
    
    public enum TermType: Equatable, Sendable {
        case required
        case optional
    }
    
    public init(id: UUID = UUID(), title: String, type: TermType, contentURL: URL? = nil, note: String? = nil) {
        self.id = id
        self.title = title
        self.type = type
        self.contentURL = contentURL
        self.note = note
    }
}
