//
//  ServerEnvironment.swift
//  CoreKit
//
//  앱 API와 웹이 바라보는 서버를 정하는 단일 창구(#551).
//  Release는 빌드 값(BASE_URL · WEB_URL, 운영)만 쓴다. Debug · Beta는 테스트용 서버 전환에서 고른 서버를 쓰되,
//  실행 중에는 바꾸지 않고 다음 실행부터 적용한다 — 홈 · 대회 탭 · 상세 · 앱 API가 서로 다른 서버를 보지 않게.
//

import Foundation

public enum ServerEnvironment {
    public enum Server: String, CaseIterable, Sendable, Equatable {
        case prod
        case dev
    }

    /// 이 실행이 쓰는 서버. 처음 읽을 때 정해지고 실행이 끝날 때까지 바뀌지 않는다.
    public static let current: Server = {
#if DEBUG || BETA
        selected
#else
        .prod
#endif
    }()

    /// 앱 API 주소(끝 슬래시 없음). 비어 있으면 Info.plist 설정 누락.
    public static var apiBaseURL: String {
#if DEBUG || BETA
        if current == .prod {
            return infoString(Key.prodAPICandidate)
        }
#endif
        return infoString(Key.buildAPI)
    }

    /// 웹 주소(끝 슬래시 없음). 비어 있으면 Info.plist 설정 누락.
    public static var webBaseURL: String {
#if DEBUG || BETA
        if current == .prod {
            return infoString(Key.prodWebCandidate)
        }
#endif
        return infoString(Key.buildWeb)
    }

    /// 테스트용 서버 전환에서 고를 수 있는 서버. Release와 운영 후보 주소가 없는 구성에서는 비어 있다.
    public static var switchableServers: [Server] {
#if DEBUG || BETA
        let hasProd = !infoString(Key.prodAPICandidate).isEmpty && !infoString(Key.prodWebCandidate).isEmpty
        return hasProd ? [.prod, .dev] : []
#else
        return []
#endif
    }

    /// 고른 서버(다음 실행에 쓸 서버). `current`와 다르면 재시작을 기다리는 중이다.
    public static var selected: Server {
#if DEBUG || BETA
        guard
            let raw = UserDefaults.standard.string(forKey: Key.selected),
            let server = Server(rawValue: raw),
            switchableServers.contains(server)
        else { return .dev }
        return server
#else
        return .prod
#endif
    }

    /// 다음 실행에 쓸 서버를 저장한다. 이번 실행의 주소는 바뀌지 않는다.
    public static func select(_ server: Server) {
#if DEBUG || BETA
        UserDefaults.standard.set(server.rawValue, forKey: Key.selected)
#endif
    }

    /// 지난 실행과 서버가 달라졌는지. 처음 읽을 때 이번 서버를 기록하고, 실행 동안 같은 값을 돌려준다.
    /// 달라졌으면 저장된 토큰 · 웹 세션 쿠키 · 기기 푸시 토큰 연결은 지난 서버 것이라 읽는 쪽이 정리한다
    /// — 서버를 고른 뒤 재시작 전에 다시 로그인한 경우.
    public static let didChangeSinceLastLaunch: Bool = {
#if DEBUG || BETA
        let defaults = UserDefaults.standard
        let last = defaults.string(forKey: Key.lastLaunched).flatMap(Server.init(rawValue:)) ?? .dev
        defaults.set(current.rawValue, forKey: Key.lastLaunched)
        return last != current
#else
        return false
#endif
    }()

    private enum Key {
        static let buildAPI = "BASE_URL"
        static let buildWeb = "WEB_URL"
        static let prodAPICandidate = "DEBUG_BASE_URL_PROD"
        static let prodWebCandidate = "DEBUG_WEB_URL_PROD"
        static let selected = "debug.server.selected"
        static let lastLaunched = "debug.server.lastLaunched"
    }

    private static func infoString(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
    }
}
