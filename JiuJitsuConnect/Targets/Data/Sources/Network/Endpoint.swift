//
//  Endpoint.swift
//  Data
//
//  Created by suni on 9/29/25.
//

import Foundation
import CoreKit

public protocol Endpoint: Sendable {
    var baseURL: String { get }
    var path: String { get }
    var method: HTTPMethod { get }
    var headers: [String: String]? { get }
    var queryParameters: [String: String]? { get } // GET 파라미터용
    var body: Data? { get }
    var timeout: TimeInterval { get } // 타임아웃 설정
    /// 401 수신 시 토큰 자동 갱신 후 재시도를 허용할지 여부.
    /// 토큰 생명주기를 직접 다루는 인증 엔드포인트(login/refresh/logout)는 false로 둬
    /// 인터셉터 재귀·로그인 도중 잘못된 세션 만료 통지를 막는다.
    var allowsAuthRetry: Bool { get }
    /// 저장된 accessToken을 `Authorization: Bearer`로 자동 주입할지 여부.
    /// 로그인·refresh처럼 토큰을 새로 발급받는 요청에 만료 토큰이 실리면 서버 JWT 필터가
    /// 본문을 보기 전에 A0003(만료된 토큰)으로 거부하므로, 이런 엔드포인트는 false로 둔다.
    var requiresAuth: Bool { get }
}

public enum HTTPMethod: String {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case delete = "DELETE"
}

public extension Endpoint {

    /// 앱 API 주소. 테스트용 서버 전환(Debug · Beta)이 고른 서버를 따른다(#551).
    var baseURL: String {
        let baseURL = ServerEnvironment.apiBaseURL
        guard !baseURL.isEmpty else {
            fatalError("BASE_URL is not set in Info.plist")
        }
        return baseURL
    }
    
    // 기본값 설정
    var headers: [String: String]? {
        return ["Content-Type": "application/json"]
    }
    
    var queryParameters: [String: String]? {
        return nil
    }
    
    var timeout: TimeInterval {
        return 30.0
    }

    var allowsAuthRetry: Bool { true }

    var requiresAuth: Bool { true }

    var body: Data? { nil }
    
    func asURLRequest() -> URLRequest? {
        guard var urlComponents = URLComponents(string: baseURL) else { return nil }
        urlComponents.path += path
        
        // Query parameters 추가
        if let queryParams = queryParameters, !queryParams.isEmpty {
            urlComponents.queryItems = queryParams.map { 
                URLQueryItem(name: $0.key, value: $0.value) 
            }
        }
        
        guard let url = urlComponents.url else { return nil }
        
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = method.rawValue
        urlRequest.timeoutInterval = timeout
        
        headers?.forEach {
            urlRequest.addValue($0.value, forHTTPHeaderField: $0.key)
        }
        
        urlRequest.httpBody = body
        
        return urlRequest
    }
}
