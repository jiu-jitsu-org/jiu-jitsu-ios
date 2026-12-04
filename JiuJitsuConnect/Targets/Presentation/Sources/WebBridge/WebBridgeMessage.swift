//
//  WebBridgeMessage.swift
//  Presentation
//
//  네이티브 ↔ 웹뷰 통신 계약(Contract)의 단일 출처(Single Source of Truth).
//  FE의 `src/shared/lib/native-bridge/messages.ts`와 1:1로 대응한다.
//
//  - 웹 → 네이티브 (Outbound, 웹 기준): `window.webkit.messageHandlers.AppBridge.postMessage(msg)`
//  - 네이티브 → 웹 (Inbound, 웹 기준): `window.WebBridge.receive(jsonString)`
//
//  메시지 `type`은 양 플랫폼(Swift/Kotlin/TS)에서 enum rawValue로 그대로 쓰고
//  로그에서 grep 하기 쉽도록 UPPER_SNAKE_CASE 문자열로 고정한다.
//

import Foundation
import CoreKit

// MARK: - Bridge Source (로그 식별)

/// 브릿지 트래픽이 어느 웹뷰의 것인지 구분하는 출처 라벨.
/// 리스트·상세(서브뷰)가 각자 WKWebView를 갖고 같은 메시지를 주고받아, 로그만 보면
/// "어느 웹뷰가 갱신을 요청했고 어느 웹뷰로 응답이 갔는지"를 알 수 없었다(#26). 그 추적용이다.
enum WebBridgeSource: Equatable, Sendable {
    case list
    case detail(URL)

    var label: String {
        switch self {
        case .list:
            return "list"
        case let .detail(url):
            // 토큰·쿼리가 섞이지 않도록 경로만 남긴다.
            return "detail\(url.path)"
        }
    }
}

// MARK: - Bridge Naming / Schema

enum WebBridge {
    /// 웹 → 네이티브 수신구. `WKUserContentController.add(_:name:)`에 등록하는 핸들러 이름.
    /// FE/Android와 공유하는 고정 계약이므로 변경 시 양 플랫폼 동시 합의가 필요하다.
    static let appBridgeHandlerName = "AppBridge"

    // MARK: - Logging

    /// 브릿지 트래픽 전용 로그 카테고리. 네트워크 로그처럼 한곳에 모여 보이도록 분리한다.
    /// (`static let`은 Swift 6 strict concurrency에서 Sendable 제약이 걸리므로 함수로 제공)
    private static func logCategory() -> Log.Category {
        .custom(label: "Bridge", emoji: "🌉")
    }

    /// 웹 → 네이티브 수신 원본(raw)을 파싱 전에 구조 그대로 기록한다.
    /// `type` 누락·payload 형태 불일치 같은 계약 위반도 로그에 남도록, 해석된 요약(`logInbound`)과 별개로 호출한다.
    static func logInboundRaw(_ body: Any, source: WebBridgeSource) {
        Log.trace("⬇︎ IN  [\(source.label)] [raw] \(describeBody(body))", category: logCategory(), level: .info)
    }

    /// 웹 → 네이티브 수신 메시지(해석 결과)를 한 줄로 기록한다.
    static func logInbound(_ message: WebBridgeInboundMessage, source: WebBridgeSource) {
        Log.trace("⬇︎ IN  [\(source.label)] \(message.logSummary)", category: logCategory(), level: .info)
    }

    /// 메시지 송수신이 아닌 브릿지 처리 판단(만료 토큰 주입 보류 등)을 같은 카테고리에 남긴다.
    static func logEvent(_ message: String, source: WebBridgeSource) {
        Log.trace("··  [\(source.label)] \(message)", category: logCategory(), level: .info)
    }

    /// raw body를 사람이 읽기 좋은 형태로 기술한다.
    /// 웹이 보낸 봉투가 객체(`postMessage(obj)`)인지 JSON 문자열인지, 그리고 그 내용 전체를 노출한다.
    private static func describeBody(_ body: Any) -> String {
        if body is [String: Any] {
            return prettyJSON(from: body).map { "(object)\n\($0)" } ?? "(object) \(body)"
        }
        if let string = body as? String {
            if let json = prettyJSON(from: body) {
                return "(json-string)\n\(json)"
            }
            return "(string) \(string)"
        }
        return "(\(Swift.type(of: body))) \(body)"
    }

    /// 딕셔너리/JSON 문자열을 정렬·들여쓰기된 JSON 문자열로 변환한다(실패 시 nil).
    private static func prettyJSON(from body: Any) -> String? {
        let object: Any
        if let dictionary = body as? [String: Any] {
            object = dictionary
        } else if
            let jsonString = body as? String,
            let data = jsonString.data(using: .utf8),
            let parsed = try? JSONSerialization.jsonObject(with: data) {
            object = parsed
        } else {
            return nil
        }
        guard
            JSONSerialization.isValidJSONObject(object),
            let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
            let json = String(data: data, encoding: .utf8)
        else { return nil }
        return json
    }

    /// 네이티브 → 웹 전송 메시지를 한 줄로 기록한다.
    static func logOutbound(_ message: WebBridgeOutboundMessage, source: WebBridgeSource) {
        Log.trace("⬆︎ OUT [\(source.label)] \(message.logSummary)", category: logCategory(), level: .info)
    }

    /// 로그에 토큰 원문을 남기지 않도록 마스킹한다(앞 8자 + 길이만 노출).
    static func maskToken(_ token: String) -> String {
        guard token.count > 8 else { return "***(len=\(token.count))" }
        return "\(token.prefix(8))…(len=\(token.count))"
    }
}

// MARK: - Log Summaries (가독성용 한 줄 요약)

private extension WebBridgeInboundMessage {
    var logSummary: String {
        switch self {
        case .webViewReady:
            return "WEBVIEW_READY"
        case .pageReady:
            return "PAGE_READY"
        case let .authLoginPrompt(reason):
            return "AUTH_LOGIN_PROMPT  reason=\(reason ?? "-")"
        case let .authLoginModal(reason):
            return "AUTH_LOGIN_MODAL  reason=\(reason ?? "-")"
        case .authLogoutRequest:
            return "AUTH_LOGOUT_REQUEST"
        case .authTokenRefresh:
            return "AUTH_TOKEN_REFRESH_REQUEST"
        case let .openSubview(payload):
            return "OPEN_SUBVIEW  url=\(payload.url) presentation=\(payload.presentation.rawValue) title=\(payload.title ?? "-")"
        case .closeSubview:
            return "CLOSE_SUBVIEW  (payload 없음)"
        case let .setLeaveGuard(enabled):
            return "SET_LEAVE_GUARD  enabled=\(enabled)"
        case let .showConfirmDialog(payload):
            return "SHOW_CONFIRM_DIALOG  reqId=\(payload.requestId) destructive=\(payload.destructive)"
        case let .showSelectSheet(payload):
            return "SHOW_SELECT_SHEET  reqId=\(payload.requestId) options=\(payload.options.count)"
        case let .pickPhotos(payload):
            return "PICK_PHOTOS  reqId=\(payload.requestId) limit=\(payload.limit)"
        case let .openUserProfile(payload):
            return "OPEN_USER_PROFILE  userId=\(payload.userId) isMe=\(payload.isMe)"
        case let .openHomeFeed(filter):
            return "OPEN_HOME_FEED  \(filter?.logSummary ?? "filter=-")"
        case let .openCompetitionRecord(payload):
            return "OPEN_COMPETITION_RECORD  competitionId=\(payload.competitionId.map(String.init) ?? "-") year=\(payload.year)"
        case let .competitionAlertsEnabled(competitionId, requestId):
            return "COMPETITION_ALERTS_ENABLED  competitionId=\(competitionId.map(String.init) ?? "-") reqId=\(requestId ?? "-")"
        case let .contentAlertsEnabled(contentId, requestId):
            return "CONTENT_ALERTS_ENABLED  contentId=\(contentId.map(String.init) ?? "-") reqId=\(requestId)"
        case let .competitionHeaderTint(hex):
            return "COMPETITION_HEADER_TINT  color=\(hex ?? "null")"
        case let .homeHeaderTint(hex):
            return "HOME_HEADER_TINT  color=\(hex ?? "null")"
        case let .setSheetOpen(open, dimmed):
            return "SET_SHEET_OPEN  open=\(open) dimmed=\(dimmed)"
        case let .setTopGlass(active):
            return "SET_TOP_GLASS  active=\(active)"
        case let .contentCreated(kind):
            return "CONTENT_CREATED  kind=\(kind.rawValue)"
        case let .analyticsEvent(event):
            return "ANALYTICS_EVENT  name=\(event.name.rawValue) params=\(event.parameters.count)"
        case let .unknown(type):
            return "\(type)  (unsupported)"
        }
    }
}

private extension WebBridgeOutboundMessage {
    var logSummary: String {
        switch self {
        case let .authLoginSuccess(accessToken):
            return "AUTH_LOGIN_SUCCESS  accessToken=\(WebBridge.maskToken(accessToken))"
        case .authLoginCancelled:
            return "AUTH_LOGIN_CANCELLED"
        case .authSessionExpired:
            return "AUTH_SESSION_EXPIRED"
        case .authLogout:
            return "AUTH_LOGOUT"
        case .backPressed:
            return "BACK_PRESSED"
        case let .confirmDialogResult(requestId, outcome):
            return "CONFIRM_DIALOG_RESULT  reqId=\(requestId) result=\(outcome.rawValue)"
        case let .selectSheetResult(requestId, outcome):
            switch outcome {
            case let .submit(value, customText):
                return "SELECT_SHEET_RESULT  reqId=\(requestId) result=submit value=\(value) custom=\(customText != nil)"
            case .dismiss:
                return "SELECT_SHEET_RESULT  reqId=\(requestId) result=dismiss"
            }
        case let .photosPicked(requestId, files):
            // base64 원문은 장당 수백 KB라 로그에는 개수와 크기만 남긴다.
            let sizes = files.map { "\($0.data.count / 1024)KB" }.joined(separator: ",")
            return "PHOTOS_PICKED  reqId=\(requestId) files=\(files.count) base64=[\(sizes)]"
        case .profileUpdated:
            return "PROFILE_UPDATED"
        case let .userBlockChanged(userId, blocked):
            return "USER_BLOCK_CHANGED  userId=\(userId) blocked=\(blocked)"
        case let .competitionRecordSaved(competitionId):
            return "COMPETITION_RECORD_SAVED  competitionId=\(competitionId)"
        case let .competitionAlertsResult(requestId, deviceEnabled):
            return "COMPETITION_ALERTS_RESULT  reqId=\(requestId) deviceEnabled=\(deviceEnabled)"
        case let .contentAlertsResult(requestId, deviceEnabled):
            return "CONTENT_ALERTS_RESULT  reqId=\(requestId) deviceEnabled=\(deviceEnabled)"
        }
    }
}

// MARK: - Inbound (웹 → 네이티브)

/// 웹뷰가 `AppBridge`로 보내오는 메시지. 알 수 없는 타입은 `.unknown`으로 흡수해
/// 계약이 한쪽만 먼저 배포돼도 크래시 없이 무시할 수 있게 한다.
///
/// `CommunityFeature.Action`(public)의 연관값으로 노출되므로 public이다.
public enum WebBridgeInboundMessage: Equatable, Sendable {
    /// 웹뷰가 메시지 수신 준비를 마쳤음을 알리는 핸드셰이크.
    case webViewReady
    /// 페이지 본문이 그려지고 손이 닿는 상태가 됨(#261). WEBVIEW_READY는 모든 페이지가 공유하는 껍데기가 보내
    /// 페이지보다 먼저 올 수 있어(로딩 뼈대가 떠 있는 동안) 로딩 덮개를 걷는 기준으로 쓸 수 없다.
    /// 이 신호는 페이지 자신이 그려진 뒤 보내므로 웹 헤더의 뒤로가기·BACK_PRESSED 응답이 살아 있다.
    /// 덮개는 이 신호나 didFinish 중 먼저 온 쪽에 걷힌다 — 그림까지 다 받을 때를 기다리지 않는다. 보내지 않는 웹이면 didFinish.
    case pageReady
    /// 비로그인 행위 시도 → "로그인이 필요해요" 안내 알럿 노출 요청.
    /// 사용자가 알럿에서 [로그인]을 선택해야 로그인 모달로 이어진다(소프트 유도).
    /// `reason`은 웹과 약속한 영문 코드(jiu-jitsu-frontend#599, `messages.ts`의 `LoginPromptReason`)이고
    /// 앱은 `AnalyticsEvent.LoginReason`으로 받는다. 알럿 제목이 이 값을 따른다(#392, `AppTabFeature.loginPromptTitle`).
    /// `like` · `save` · `write` · `comment` · `reply` · `vote` · `interest` · `interest_filter` · `alert` ·
    /// `info_report` · `record` · `report` · `block` · `profile` · `session_expired` (`my_tab`은 앱 전용).
    /// 모르는 값 · 이유 없음(이유를 싣기 전 웹)은 기본 문구.
    case authLoginPrompt(reason: String?)
    /// 비로그인 행위 시도 → 로그인 모달을 즉시 노출 요청(다이렉트).
    case authLoginModal(reason: String?)
    /// 웹 주도 로그아웃 요청(선택).
    case authLogoutRequest
    /// 웹뷰가 자기 access token 만료를 감지 → 네이티브에 토큰 갱신을 위임한다(하이브리드 토큰 소유권은 네이티브).
    /// 네이티브는 저장된 refresh 토큰으로 갱신 후 AUTH_LOGIN_SUCCESS(새 토큰) 또는 AUTH_SESSION_EXPIRED로 응답한다.
    case authTokenRefresh
    /// 게시글 상세 등 동일 origin URL을 풀스크린 웹뷰(서브뷰)로 띄우라는 요청.
    case openSubview(OpenSubviewPayload)
    /// 현재 최상단 서브뷰를 닫으라는 요청(웹 헤더의 뒤로가기). 이탈 가드(작성 취소 확인 등)는
    /// 뒤로가기 버튼을 소유한 웹이 끝내고 오므로, 네이티브는 묻지 않고 닫는다.
    case closeSubview
    /// 지금 이 화면을 스와이프 백으로 바로 닫으면 안 되는지 통지(#115). 쓰던 내용이 있거나 웹 안의
    /// 시트·편집 화면이 열려 있으면 true — 그동안 네이티브는 스와이프를 막고 BACK_PRESSED를 보내
    /// 웹이 헤더 뒤로가기와 같은 처리(시트 닫기·이탈 확인)를 하게 한다. false면 스와이프로 바로 닫는다.
    case setLeaveGuard(enabled: Bool)
    /// 확인 알럿 표시 요청. 웹뷰는 자기 프레임 밖(GNB·하단 탭바)을 딤 처리할 수 없어, 풀스크린 딤이
    /// 필요한 표면은 네이티브가 소유한다. 문구는 웹이 payload로 넘기고, 결과(confirm/cancel/dismiss)는
    /// requestId로 짝지어 CONFIRM_DIALOG_RESULT로 회신한다.
    case showConfirmDialog(ConfirmDialogPayload)
    /// 선택 바텀시트 표시 요청(신고 사유 등). 항목을 웹이 넘기므로 사유가 늘어도 앱을 건드리지 않는다.
    /// 결과(submit+선택값 / dismiss)는 requestId로 짝지어 SELECT_SHEET_RESULT로 회신한다.
    case showSelectSheet(SelectSheetPayload)
    /// 사진 선택 화면 표시 요청(글쓰기 '앨범에서 선택'). 웹뷰 file input은 iOS 시스템 메뉴를 한 번 더
    /// 띄우므로 네이티브가 PHPicker를 직접 연다. 결과는 requestId로 짝지어 PHOTOS_PICKED로 회신한다.
    case pickPhotos(PickPhotosPayload)
    /// 글·댓글 작성자(사진·닉네임) 탭 → 회원 프로필 열기 요청(#116). 내 이름이면 MY 탭,
    /// 남이면 다른 회원 프로필 화면으로 간다.
    case openUserProfile(OpenUserProfilePayload)
    /// 대회 상세의 '커뮤니티에서 더 보기'(#250). 서브뷰를 닫고 홈 피드로 보내 달라는 요청이다.
    /// 웹은 capability 목록에 이 타입이 있을 때만 보내고, 없으면 OPEN_SUBVIEW('/')로 대신한다.
    /// 대회 이야기 '모두 보기'는 대회 번호를 실어 보낸다(#437 · jiu-jitsu-frontend#598). 옛 웹은 payload 없이 보내 nil이다.
    /// 글 상세의 카테고리 이름은 카테고리 번호를 실어 보낸다(#480 · jiu-jitsu-frontend#643).
    case openHomeFeed(HomeFeedFilter?)
    /// 끝난 대회 배너의 '내 기록에 남기기'(#250). 대회 이름·연도를 채운 채 내 대회 기록 추가 흐름을 열어 달라는 요청이다.
    case openCompetitionRecord(OpenCompetitionRecordPayload)
    /// 관심 대회 첫 등록 시트의 '알림 받기' · 대회 상세 종 켜기(#257 · jiu-jitsu-frontend#600). 웹은 앱 안이면 늘 보낸다.
    /// '관심 대회 알림' 설정은 웹이 서버에 저장하고(#281), 네이티브는 기기 알림이 꺼져 있으면 설정 앱으로 안내한다.
    /// capability가 있는 웹은 requestId를 실어 COMPETITION_ALERTS_RESULT를 기다렸다가 성공 토스트를 정한다(#395). 없으면 답하지 않는다.
    /// competitionId는 서버 대회 id(숫자)로 로그에만 남긴다 — 없어도 안내는 한다.
    case competitionAlertsEnabled(competitionId: Int?, requestId: String?)
    /// 글 · 밸런스 게임 상세의 알림 종을 켬(#466 · jiu-jitsu-frontend#633). 웹은 capability가 있을 때만, requestId를 늘 실어 보낸다.
    /// 대회 쪽과 같이 기기 알림을 보고(미정이면 권한 창의 답까지) CONTENT_ALERTS_RESULT로 답하며, 꺼짐 안내 · FCM 등록도 대회 쪽과 같다.
    /// contentId는 글 id(숫자)로 로그에만 남긴다.
    case contentAlertsEnabled(contentId: Int?, requestId: String)
    /// 대회 목록 맨 위 띠 색 그라데이션에 맞춰 앱 대회 탭 머리줄(상태바 포함)을 칠해 달라는 요청.
    /// hex는 `#RRGGBB`, nil이면 앱 기본 머리줄 색으로 돌린다. 스크롤하며 조금씩 옅어진 색을 여러 번 보낸다.
    case competitionHeaderTint(hex: String?)
    /// 홈 피드 맨 위 진한 띠(밸런스 게임)가 보이는 동안 앱 홈 머리줄(상태바 포함)을 그 색으로 칠해 달라는 요청.
    /// hex는 `#RRGGBB`, nil이면 흰 머리줄로 돌린다. 흰 시트가 맨 위에 닿으면 null을 보낸다.
    case homeHeaderTint(hex: String?)
    /// 웹 바텀 시트가 떠 있는지(#314 · jiu-jitsu-frontend#465). 탭 첫 화면 웹만 알린다 — 열린 동안 떠 있는 탭 바를 숨기고
    /// 가린 높이를 0으로 돌려, 시트가 탭 바 자리까지 내려오게 한다(안 그러면 그 자리를 WebKit이 시트 가장자리 색으로 채운다).
    /// `dimmed`는 웹 딤이 깔린 동안만 true다. 닫기 시작하면 `open`은 true인 채 `dimmed`만 먼저 false로 온다 —
    /// 머리줄 딤은 이 값을 따라 웹 딤과 함께 걷고, 탭 바는 시트가 다 내려간 뒤(`open` false) 돌려놓는다.
    /// 화면 표시만 바꾸는 신호라 BridgeWebView가 받아 처리하고 Feature로는 넘기지 않는다.
    case setSheetOpen(open: Bool, dimmed: Bool)
    /// 웹이 앱 머리줄 뒤까지 비치는 유리 면을 그리는지(홈 · 대회 탭 목록). 그리는 동안 앱은 머리줄 바탕을 비워 두고
    /// (글자 · 아이콘만) 웹 유리 면 한 장이 머리줄과 칩 · 필터 줄을 끊김 없이 덮게 한다. 옛 웹은 보내지 않아 흰 머리줄 그대로다.
    /// 화면 표시만 바꾸는 신호라 BridgeWebView가 받아 처리하고 Feature로는 넘기지 않는다.
    case setTopGlass(Bool)
    /// 글 · 댓글(답글 · 밸런스 게임 댓글 포함) 등록 성공(#333 · jiu-jitsu-frontend#495). 웹은 매번 보내고(capability 확인 없음),
    /// 알림 권한 안내를 띄울지는 앱(AppTab)이 정한다.
    case contentCreated(ContentCreatedKind)
    /// 웹 화면의 분석 기록(#424 · jiu-jitsu-frontend#585). 앱이 웹 대신 GA에 남겨 한 사람이 한 명으로 세어진다.
    /// 사전에 있는 이름 · 문자열 또는 정수 값만 받고, `surface`는 webview로 붙인다. 회신 없음.
    /// OSS 도메인에서 온 것만 받는 검사는 메시지를 받은 프레임을 아는 BridgeWebView가 한다.
    case analyticsEvent(AnalyticsEvent)
    /// 계약에 없는 타입(상위 버전/오타 등) — 무시 대상.
    case unknown(type: String)

    private enum MessageType: String {
        case webViewReady = "WEBVIEW_READY"
        case pageReady = "PAGE_READY"
        case authLoginPrompt = "AUTH_LOGIN_PROMPT"
        case authLoginModal = "AUTH_LOGIN_MODAL"
        case authLogoutRequest = "AUTH_LOGOUT_REQUEST"
        case authTokenRefresh = "AUTH_TOKEN_REFRESH_REQUEST"
        case openSubview = "OPEN_SUBVIEW"
        case closeSubview = "CLOSE_SUBVIEW"
        case setLeaveGuard = "SET_LEAVE_GUARD"
        case showConfirmDialog = "SHOW_CONFIRM_DIALOG"
        case showSelectSheet = "SHOW_SELECT_SHEET"
        case pickPhotos = "PICK_PHOTOS"
        case openUserProfile = "OPEN_USER_PROFILE"
        case openHomeFeed = "OPEN_HOME_FEED"
        case openCompetitionRecord = "OPEN_COMPETITION_RECORD"
        case competitionAlertsEnabled = "COMPETITION_ALERTS_ENABLED"
        case contentAlertsEnabled = "CONTENT_ALERTS_ENABLED"
        case competitionHeaderTint = "COMPETITION_HEADER_TINT"
        case homeHeaderTint = "HOME_HEADER_TINT"
        case setSheetOpen = "SET_SHEET_OPEN"
        case setTopGlass = "SET_TOP_GLASS"
        case contentCreated = "CONTENT_CREATED"
        case analyticsEvent = "ANALYTICS_EVENT"
    }

    /// `WKScriptMessage.body`를 파싱한다.
    /// iOS는 `postMessage(객체)` 형태라 보통 `[String: Any]`(NSDictionary)로 들어오지만,
    /// 플랫폼/구현차로 JSON 문자열이 올 수도 있어 둘 다 허용한다.
    // 메시지 종류마다 case 하나인 평평한 분기라 종류가 늘면 복잡도도 는다 — 나누면 계약이 한눈에 안 보인다.
    // swiftlint:disable:next cyclomatic_complexity
    static func decode(from body: Any) -> WebBridgeInboundMessage? {
        guard let object = normalizedObject(from: body) else {
            Log.trace("WebBridge inbound 파싱 실패: \(body)", category: .network, level: .error)
            return nil
        }
        guard let rawType = object["type"] as? String else {
            Log.trace("WebBridge inbound에 type 누락", category: .network, level: .error)
            return nil
        }

        let payload = object["payload"] as? [String: Any]

        switch MessageType(rawValue: rawType) {
        case .webViewReady:
            return .webViewReady
        case .pageReady:
            return .pageReady
        case .authLoginPrompt:
            return .authLoginPrompt(reason: payload?["reason"] as? String)
        case .authLoginModal:
            return .authLoginModal(reason: payload?["reason"] as? String)
        case .authLogoutRequest:
            return .authLogoutRequest
        case .authTokenRefresh:
            return .authTokenRefresh
        case .openSubview:
            return decodeOpenSubview(payload)
        case .closeSubview:
            return .closeSubview
        case .setLeaveGuard:
            // enabled가 없으면 어느 쪽인지 알 수 없어 무시하고 직전 상태를 유지한다
            // (false로 간주하면 작성 중인 화면이 확인 없이 스와이프로 닫힐 수 있다).
            guard let enabled = payload?["enabled"] as? Bool else {
                Log.trace("SET_LEAVE_GUARD payload enabled 누락", category: .network, level: .error)
                return nil
            }
            return .setLeaveGuard(enabled: enabled)
        case .showConfirmDialog:
            // requestId·title·confirmText는 필수. 하나라도 없으면 회신할 대상/문구가 없어 무시한다
            // (웹은 무응답을 타임아웃 후 cancel로 간주하므로 화면이 멈추지 않는다).
            guard
                let requestId = payload?["requestId"] as? String, !requestId.isEmpty,
                let title = payload?["title"] as? String,
                let confirmText = payload?["confirmText"] as? String
            else {
                Log.trace("SHOW_CONFIRM_DIALOG payload 필수 필드 누락", category: .network, level: .error)
                return nil
            }
            // titleParts는 두 조각이 모두 있어야 의미가 있다. 하나라도 빠지면 title 폴백으로 그린다.
            let titleParts: ConfirmDialogPayload.TitleParts? = {
                guard
                    let parts = payload?["titleParts"] as? [String: Any],
                    let truncatable = parts["truncatable"] as? String,
                    let suffix = parts["suffix"] as? String
                else { return nil }
                return .init(truncatable: truncatable, suffix: suffix)
            }()
            return .showConfirmDialog(
                ConfirmDialogPayload(
                    requestId: requestId,
                    title: title,
                    titleParts: titleParts,
                    message: payload?["message"] as? String,
                    confirmText: confirmText,
                    cancelText: payload?["cancelText"] as? String,
                    destructive: payload?["destructive"] as? Bool ?? false,
                    dismissOnOutsideTap: payload?["dismissOnOutsideTap"] as? Bool ?? true
                )
            )
        case .showSelectSheet:
            guard
                let requestId = payload?["requestId"] as? String, !requestId.isEmpty,
                let title = payload?["title"] as? String,
                let submitText = payload?["submitText"] as? String
            else {
                Log.trace("SHOW_SELECT_SHEET payload 필수 필드 누락", category: .network, level: .error)
                return nil
            }
            // value/label이 없는 항목은 선택·전송이 불가능하므로 건너뛴다.
            let options: [SelectSheetPayload.Option] = (payload?["options"] as? [[String: Any]] ?? [])
                .compactMap { raw in
                    guard
                        let value = raw["value"] as? String,
                        let label = raw["label"] as? String
                    else { return nil }
                    return SelectSheetPayload.Option(
                        value: value,
                        label: label,
                        allowsCustomText: raw["allowsCustomText"] as? Bool ?? false
                    )
                }
            return .showSelectSheet(
                SelectSheetPayload(
                    requestId: requestId,
                    title: title,
                    message: payload?["message"] as? String,
                    options: options,
                    customTextPlaceholder: payload?["customTextPlaceholder"] as? String,
                    // 웹이 넘긴 값을 쓰고, 값이 없거나(구버전 웹) 0 이하면 기본값으로 제한한다.
                    customTextMaxLength: (payload?["customTextMaxLength"] as? NSNumber)
                        .map(\.intValue)
                        .flatMap { $0 > 0 ? $0 : nil }
                        ?? SelectSheetPayload.defaultCustomTextMaxLength,
                    submitText: submitText
                )
            )
        case .pickPhotos:
            // limit은 남은 첨부 자리라 0 이하가 올 수도 있다. 디코드는 그대로 두고 판단은 Feature가 한다
            // (requestId가 있으면 빈 결과라도 회신해야 웹이 5분 타임아웃까지 기다리지 않는다).
            guard
                let requestId = payload?["requestId"] as? String, !requestId.isEmpty,
                let limit = (payload?["limit"] as? NSNumber)?.intValue
            else {
                Log.trace("PICK_PHOTOS payload 필수 필드 누락", category: .network, level: .error)
                return nil
            }
            return .pickPhotos(PickPhotosPayload(requestId: requestId, limit: limit))
        case .openUserProfile:
            guard
                let userId = (payload?["userId"] as? NSNumber)?.intValue,
                let isMe = payload?["isMe"] as? Bool
            else {
                Log.trace("OPEN_USER_PROFILE payload 필수 필드 누락", category: .network, level: .error)
                return nil
            }
            return .openUserProfile(OpenUserProfilePayload(userId: userId, isMe: isMe))
        case .openHomeFeed:
            return .openHomeFeed(HomeFeedFilter(payload: payload))
        case .openCompetitionRecord:
            guard let record = OpenCompetitionRecordPayload(payload: payload) else {
                Log.trace("OPEN_COMPETITION_RECORD payload 필수 필드 누락", category: .network, level: .error)
                return nil
            }
            return .openCompetitionRecord(record)
        case .competitionAlertsEnabled:
            let competitionId = OpenCompetitionRecordPayload.parseCompetitionId(payload?["competitionId"])
            let requestId = (payload?["requestId"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            return .competitionAlertsEnabled(competitionId: competitionId, requestId: requestId)
        case .contentAlertsEnabled:
            // 답을 기다리는 웹만 보내는 메시지라 requestId가 없으면 받을 곳이 없다 — 무시한다.
            guard let requestId = (payload?["requestId"] as? String).flatMap({ $0.isEmpty ? nil : $0 }) else {
                Log.trace("CONTENT_ALERTS_ENABLED requestId 누락", category: .network, level: .error)
                return nil
            }
            let contentId = OpenCompetitionRecordPayload.parseCompetitionId(payload?["contentId"])
            return .contentAlertsEnabled(contentId: contentId, requestId: requestId)
        case .competitionHeaderTint:
            // `#RRGGBB`만 받는다. 형식이 어긋나면 null과 같이 기본색으로 돌린다(엉뚱한 색이 남지 않게).
            return .competitionHeaderTint(hex: headerTintHex(payload))
        case .homeHeaderTint:
            return .homeHeaderTint(hex: headerTintHex(payload))
        case .setSheetOpen:
            // 값이 어긋나면 닫힘으로 본다 — 탭 바가 숨은 채 갇히지 않게.
            let open = (payload?["open"] as? Bool) ?? false
            // dimmed를 보내지 않는 옛 웹은 열림과 같다고 본다.
            return .setSheetOpen(open: open, dimmed: open && (payload?["dimmed"] as? Bool ?? true))
        case .setTopGlass:
            // 값이 어긋나면 꺼짐으로 본다 — 머리줄이 빈 채로 글이 비쳐 보이지 않게.
            return .setTopGlass((payload?["active"] as? Bool) ?? false)
        case .contentCreated:
            return decodeContentCreated(payload)
        case .analyticsEvent:
            return decodeAnalyticsEvent(payload)
        case .none:
            return .unknown(type: rawType)
        }
    }

    /// 머리줄 색 신호의 `color`. `#RRGGBB`가 아니면 nil(기본색)로 본다.
    private static func headerTintHex(_ payload: [String: Any]?) -> String? {
        (payload?["color"] as? String).flatMap {
            $0.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil ? $0 : nil
        }
    }

    private static func decodeOpenSubview(_ payload: [String: Any]?) -> WebBridgeInboundMessage? {
        // url은 필수. 빈 값/누락이면 띄울 대상이 없으므로 무시한다(동일 origin 검사는 Feature가 수행).
        guard let urlString = payload?["url"] as? String, !urlString.isEmpty else {
            Log.trace("OPEN_SUBVIEW payload url 누락/빈값", category: .network, level: .error)
            return nil
        }
        let presentation = (payload?["presentation"] as? String)
            .flatMap(OpenSubviewPayload.Presentation.init(rawValue:)) ?? .push
        return .openSubview(
            OpenSubviewPayload(
                url: urlString,
                title: payload?["title"] as? String,
                presentation: presentation
            )
        )
    }

    private static func decodeContentCreated(_ payload: [String: Any]?) -> WebBridgeInboundMessage? {
        guard let kind = (payload?["kind"] as? String).flatMap(ContentCreatedKind.init(rawValue:)) else {
            Log.trace("CONTENT_CREATED payload 필수 필드 누락", category: .network, level: .error)
            return nil
        }
        return .contentCreated(kind)
    }

    /// 사전에 없는 이름, 문자열 · 정수가 아닌 값(참거짓 · 소수 · 객체)이 하나라도 있으면 기록 전체를 버린다.
    /// 값 하나만 빼고 보내면 계약이 어긋난 채 잘못된 기록이 쌓인다. 길이 · 개수 검사는 분석 클라이언트가 한다.
    private static func decodeAnalyticsEvent(_ payload: [String: Any]?) -> WebBridgeInboundMessage? {
        guard let rawName = payload?["name"] as? String else {
            Log.trace("ANALYTICS_EVENT payload name 누락", category: .network, level: .error)
            return nil
        }
        guard let name = AnalyticsEvent.Name(rawValue: rawName) else {
            Log.trace("ANALYTICS_EVENT 사전에 없는 이름이라 버림: \(rawName)", category: .network, level: .error)
            return nil
        }
        var parameters: [String: AnalyticsEvent.Value] = [:]
        for (key, raw) in payload?["params"] as? [String: Any] ?? [:] {
            guard let value = analyticsValue(raw) else {
                Log.trace("ANALYTICS_EVENT \(rawName) 꼬리표 \(key) 값 형식이 달라 버림", category: .network, level: .error)
                return nil
            }
            parameters[key] = value
        }
        return .analyticsEvent(AnalyticsEvent(name, parameters: parameters, surface: .webview))
    }

    /// JSON 문자열은 그대로, JSON 숫자(NSNumber)는 정수일 때만. 참거짓도 NSNumber로 오므로 따로 거른다.
    /// 범위는 웹(JS)이 정확히 나타낼 수 있는 정수(±2^53)까지 — 그 밖은 웹에서 이미 값이 틀어져 온다.
    private static func analyticsValue(_ raw: Any) -> AnalyticsEvent.Value? {
        if let text = raw as? String { return .string(text) }
        guard let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let double = number.doubleValue
        guard double.isFinite, double == double.rounded(), abs(double) <= 9_007_199_254_740_991 else { return nil }
        return .int(number.intValue)
    }

    private static func normalizedObject(from body: Any) -> [String: Any]? {
        if let dictionary = body as? [String: Any] {
            return dictionary
        }
        if
            let jsonString = body as? String,
            let data = jsonString.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return object
        }
        return nil
    }
}

// MARK: - OPEN_USER_PROFILE Payload

/// `OPEN_USER_PROFILE` 페이로드. `userId`는 글·댓글 응답의 `author.id`다.
/// `CONTENT_CREATED`로 알린 것 — 답글 · 밸런스 게임 댓글도 COMMENT다.
public enum ContentCreatedKind: String, Equatable, Sendable {
    case post = "POST"
    case comment = "COMMENT"
    /// 밸런스 게임 투표가 서버에 반영되고 선택이 남음(#543). 웹은 연타를 서버와 맞춘 뒤 한 번 보낸다.
    case vote = "VOTE"
}

public struct OpenUserProfilePayload: Equatable, Sendable {
    public let userId: Int
    /// 웹이 판단한 "내 글·댓글" 여부. 남에게 보이는 모습이 아니라 내가 고칠 수 있는 MY로 보낼지 가른다.
    public let isMe: Bool

    public init(userId: Int, isMe: Bool) {
        self.userId = userId
        self.isMe = isMe
    }
}

// MARK: - OPEN_SUBVIEW Payload

/// `OPEN_SUBVIEW` 페이로드. 게시글 상세 등 동일 origin URL을 풀스크린 웹뷰로 여는 데 필요한 정보.
/// `CommunityFeature.Action`의 연관값으로 노출되므로 public이다.
public struct OpenSubviewPayload: Equatable, Sendable {
    /// 서브뷰 표시 방식. 기본은 push(네비게이션 스택), modal은 fullScreenCover.
    public enum Presentation: String, Sendable {
        case push
        case modal
    }

    /// 동일 origin 절대경로(예: https://.../community/123).
    public let url: String
    /// 웹 헤더 렌더 전 임시 제목(선택).
    public let title: String?
    /// push(기본) | modal.
    public let presentation: Presentation

    public init(url: String, title: String?, presentation: Presentation) {
        self.url = url
        self.title = title
        self.presentation = presentation
    }
}

// MARK: - Dialog Payloads (SHOW_CONFIRM_DIALOG / SHOW_SELECT_SHEET)

/// `SHOW_CONFIRM_DIALOG` 페이로드 — 네이티브가 그릴 확인 알럿. 문구·라벨은 전부 웹이 채운다.
/// `WebBridgeInboundMessage`(public)의 연관값으로 노출되므로 public이다.
public struct ConfirmDialogPayload: Equatable, Sendable {
    /// 제목을 "말줄임 가능한 앞부분 + 항상 온전히 보여야 하는 접미사"로 나눈 것.
    /// (예: 닉네임 + "님 차단") 말줄임 폭은 렌더링 시점에만 알 수 있어 알럿을 소유한 네이티브가 처리한다.
    public struct TitleParts: Equatable, Sendable {
        public let truncatable: String
        public let suffix: String

        public init(truncatable: String, suffix: String) {
            self.truncatable = truncatable
            self.suffix = suffix
        }
    }

    /// 웹이 발급하는 요청 식별자 — 결과 회신을 이 값으로 매칭한다.
    public let requestId: String
    /// 완성 제목. `titleParts`가 있으면 그쪽이 우선이고, 이 값은 구버전 웹 호환용 폴백이다.
    public let title: String
    /// 있으면 제목을 1줄 고정으로 그리고 `truncatable`만 말줄임한다. 없으면 `title`을 그대로 쓴다.
    public let titleParts: TitleParts?
    public let message: String?
    public let confirmText: String
    /// 미지정 시 네이티브가 "취소"를 쓴다.
    public let cancelText: String?
    /// true면 확인 버튼을 위험색(destructive)으로 그린다.
    public let destructive: Bool
    /// 딤 바깥 탭으로 닫을 수 있는지(미지정 시 true). 바깥 탭 닫힘은 dismiss로 회신한다.
    public let dismissOnOutsideTap: Bool

    public init(
        requestId: String,
        title: String,
        titleParts: TitleParts? = nil,
        message: String?,
        confirmText: String,
        cancelText: String?,
        destructive: Bool,
        dismissOnOutsideTap: Bool
    ) {
        self.requestId = requestId
        self.title = title
        self.titleParts = titleParts
        self.message = message
        self.confirmText = confirmText
        self.cancelText = cancelText
        self.destructive = destructive
        self.dismissOnOutsideTap = dismissOnOutsideTap
    }
}

/// `SHOW_SELECT_SHEET` 페이로드 — 네이티브가 그릴 선택 바텀시트(신고 사유 등).
public struct SelectSheetPayload: Equatable, Sendable {
    /// 선택 항목. value는 API로 보낼 코드, label은 사용자에게 보일 문구.
    public struct Option: Equatable, Sendable {
        public let value: String
        public let label: String
        /// 고르면 자유 입력 필드를 함께 노출한다(신고 사유의 "기타" 등).
        public let allowsCustomText: Bool

        public init(value: String, label: String, allowsCustomText: Bool) {
            self.value = value
            self.label = label
            self.allowsCustomText = allowsCustomText
        }
    }

    public let requestId: String
    public let title: String
    /// 제목 아래 보조 설명(선택).
    public let message: String?
    public let options: [Option]
    /// 자유 입력 필드의 placeholder(선택).
    public let customTextPlaceholder: String?
    /// 자유 입력 최대 글자 수(#107). 웹이 정책 값을 넘기므로 숫자가 바뀌어도 앱 배포가 필요 없다.
    public let customTextMaxLength: Int?
    /// 웹이 값을 넘기지 않을 때의 제한. 200은 기획 정책이 아닌 임시 기준으로, QA에서 바뀔 수 있다.
    static let defaultCustomTextMaxLength = 200
    public let submitText: String

    public init(
        requestId: String,
        title: String,
        message: String?,
        options: [Option],
        customTextPlaceholder: String?,
        customTextMaxLength: Int? = nil,
        submitText: String
    ) {
        self.requestId = requestId
        self.title = title
        self.message = message
        self.options = options
        self.customTextPlaceholder = customTextPlaceholder
        self.customTextMaxLength = customTextMaxLength
        self.submitText = submitText
    }
}

// MARK: - Dialog Result Outcomes (네이티브 → 웹 회신 값)

/// 확인 알럿 종료 사유. dismiss = 바깥 탭·시스템 닫힘 등 명시적 버튼이 아닌 닫힘.
public enum ConfirmDialogOutcome: String, Sendable {
    case confirm
    case cancel
    case dismiss
}

/// 선택 시트 종료 결과. submit이면 선택된 항목의 value(+자유 입력)를 함께 싣는다.
public enum SelectSheetOutcome: Equatable, Sendable {
    case submit(value: String, customText: String?)
    case dismiss
}

// MARK: - Photo Picker (PICK_PHOTOS / PHOTOS_PICKED)

/// `PICK_PHOTOS` 페이로드 — 네이티브가 열 사진 선택 화면.
public struct PickPhotosPayload: Equatable, Sendable {
    public let requestId: String
    /// 고를 수 있는 최대 장수(웹의 남은 첨부 자리, 1~3) → PHPicker `selectionLimit`.
    public let limit: Int

    public init(requestId: String, limit: Int) {
        self.requestId = requestId
        self.limit = limit
    }
}

/// `PHOTOS_PICKED`에 실어 보내는 사진 1장. 네이티브가 JPEG·긴 변 2400px 이내로 줄여 담는다.
public struct PickedPhoto: Equatable, Sendable {
    /// 확장자 포함 파일 이름(예: "IMG_0012.jpg").
    public let name: String
    public let mimeType: String
    /// 바이트의 base64 문자열(`data:` 접두사 없이).
    public let data: String

    public init(name: String, mimeType: String, data: String) {
        self.name = name
        self.mimeType = mimeType
        self.data = data
    }
}

// MARK: - Capabilities (window.AppBridgeCapabilities)

/// 웹이 **보내기 전에** 앱의 지원 여부를 알아야 하는 웹 → 네이티브 메시지.
/// PICK_PHOTOS는 탭 직후 file input을 열지 네이티브에 맡길지 정해야 해서(사용자 제스처 제약),
/// "보내 보고 응답 없으면 폴백"이 불가능하다. 그래서 페이지 스크립트보다 먼저 목록을 주입한다.
/// 목록이 없는 웹뷰(구버전 앱·리스트)에서 웹은 기존 file input을 쓴다.
enum WebBridgeCapability: String, Equatable, Sendable {
    case pickPhotos = "PICK_PHOTOS"
    /// 대회 상세 서브뷰만 알린다(#250). 목록이 없으면 웹은 OPEN_SUBVIEW('/')로 대신한다.
    case openHomeFeed = "OPEN_HOME_FEED"
    /// 대회 상세 서브뷰만 알린다(#250). 목록이 없으면 웹은 '내 기록에 남기기'를 보내지 않는다.
    case openCompetitionRecord = "OPEN_COMPETITION_RECORD"
    /// 대회 탭 목록 웹만 알린다. 목록이 없으면 웹은 머리줄 색을 보내지 않는다(앱 기본색 그대로).
    case competitionHeaderTint = "COMPETITION_HEADER_TINT"
    /// 홈 리스트 웹만 알린다. 목록이 없으면 웹은 머리줄 색을 보내지 않는다(앱 흰 머리줄 그대로).
    case homeHeaderTint = "HOME_HEADER_TINT"
    /// 탭 첫 화면 웹(떠 있는 탭 바 밑까지 그리는 웹뷰)만 알린다(#314). 목록이 없으면 웹은 시트 열림을 보내지 않는다.
    case setSheetOpen = "SET_SHEET_OPEN"
    /// 머리줄 뒤까지 그리는 탭 첫 화면 웹(홈 · 대회 목록)만 알린다. 웹뷰 위쪽이 머리줄에 가린 높이는
    /// `--app-header-obscured-top`으로 넘긴다. 목록이 없으면 웹은 유리 면을 그리지 않고 신호도 보내지 않는다.
    case setTopGlass = "SET_TOP_GLASS"
    /// 모든 웹뷰가 알린다(#424, BridgeWebView가 붙임). 목록이 없으면 웹은 기록을 버린다. 있으면 서브뷰 주소에 `?from=`을 싣는다.
    case analyticsEvent = "ANALYTICS_EVENT"
    /// 모든 웹뷰가 알린다(#395, BridgeWebView가 붙임). 있으면 웹은 requestId를 실어 보내고 COMPETITION_ALERTS_RESULT를 기다린다.
    /// 없으면(옛 앱) 지금처럼 바로 성공 토스트를 띄운다.
    case competitionAlertsEnabled = "COMPETITION_ALERTS_ENABLED"
    /// 모든 웹뷰가 알린다(#466, BridgeWebView가 붙임). 있을 때만 웹은 글 · 밸런스 게임 종을 켤 때 이 메시지를 보내고 CONTENT_ALERTS_RESULT를 기다린다.
    /// 없으면(옛 앱) 보내지 않고 바로 토스트를 띄운다.
    case contentAlertsEnabled = "CONTENT_ALERTS_ENABLED"

    /// `window.AppBridgeCapabilities = [...]`를 정의하는 스크립트 소스. 직렬화 실패 시 nil.
    static func injectionScriptSource(for capabilities: [WebBridgeCapability]) -> String? {
        guard
            let data = try? JSONSerialization.data(withJSONObject: capabilities.map(\.rawValue)),
            let list = String(data: data, encoding: .utf8)
        else { return nil }
        return "window.AppBridgeCapabilities = \(list);"
    }
}

// MARK: - Origin 검사

/// 서브뷰로 열려는 URL이 호스트 웹뷰와 동일 origin(scheme+host+port)인지 검사한다.
/// 외부 도메인이 네이티브 풀스크린 웹뷰로 열려 세션 쿠키가 새는 것을 막는다.
enum WebOrigin {
    static func isSameOrigin(_ lhs: URL, as rhs: URL) -> Bool {
        guard let lhsKey = originKey(lhs), let rhsKey = originKey(rhs) else { return false }
        return lhsKey == rhsKey
    }

    /// 같은 웹 화면인지 — 호스트와 경로만 본다(끝 `/` 무시). 웹은 서브뷰 주소에 `?from=`(#424)을, 공유 주소에 utm을 붙여
    /// 같은 글도 쿼리가 다를 수 있다. 같은 글 푸시 · 링크가 보고 있는 상세를 하나 더 쌓지 않게 쓴다.
    static func isSamePage(_ lhs: URL, _ rhs: URL) -> Bool {
        func key(_ url: URL) -> String {
            var path = url.path
            while path.count > 1, path.hasSuffix("/") { path.removeLast() }
            return "\(url.host?.lowercased() ?? "")\(path)"
        }
        return key(lhs) == key(rhs)
    }

    private static func originKey(_ url: URL) -> String? {
        guard
            let scheme = url.scheme?.lowercased(),
            let host = url.host?.lowercased()
        else { return nil }
        // 포트 미표기는 스킴 기본 포트로 정규화해 `https://h` == `https://h:443`이 되게 한다.
        let port = url.port ?? defaultPort(for: scheme)
        return "\(scheme)://\(host):\(port.map(String.init) ?? "-")"
    }

    private static func defaultPort(for scheme: String) -> Int? {
        switch scheme {
        case "https": return 443
        case "http": return 80
        default: return nil
        }
    }
}

// MARK: - Outbound (네이티브 → 웹)

/// 네이티브가 `window.WebBridge.receive(...)`로 주입하는 메시지.
enum WebBridgeOutboundMessage: Equatable, Sendable {
    /// 로그인 성공, 토큰 전달. (정책: accessToken만 전달, refreshToken은 네이티브 보관)
    case authLoginSuccess(accessToken: String)
    /// 사용자가 로그인 취소 → 대기 중 행위 폐기.
    case authLoginCancelled
    /// 토큰 만료 통지 → 웹 세션 정리.
    case authSessionExpired
    /// 네이티브 주도 로그아웃 → 웹 세션 정리.
    case authLogout
    /// 가드(SET_LEAVE_GUARD enabled:true) 중 스와이프 백 시도 통지(#115). 네이티브는 화면을 닫지 않고,
    /// 웹이 헤더 뒤로가기와 같은 처리를 한 뒤 실제로 나갈 때만 CLOSE_SUBVIEW를 보낸다.
    case backPressed
    /// SHOW_CONFIRM_DIALOG의 결과. requestId로 어느 요청의 답인지 웹이 식별한다.
    case confirmDialogResult(requestId: String, outcome: ConfirmDialogOutcome)
    /// SHOW_SELECT_SHEET의 결과. submit이면 선택값(+자유 입력)을 함께 싣는다.
    case selectSheetResult(requestId: String, outcome: SelectSheetOutcome)
    /// PICK_PHOTOS의 결과. 고른 순서대로이며, 취소면 빈 배열이다.
    case photosPicked(requestId: String, files: [PickedPhoto])
    /// MY에서 프로필(띠 등)을 저장함 → 웹이 들고 있는 내 프로필을 다시 불러온다(jiu-jitsu-frontend#413).
    case profileUpdated
    /// 남의 프로필 ⋯에서 회원을 차단·해제함(#328) → 웹이 떠 있는 화면을 다시 불러와 그 회원 글·댓글을 가리거나 다시 보인다(jiu-jitsu-frontend#488).
    case userBlockChanged(userId: Int, blocked: Bool)
    /// 대회 상세 · 대회 탭 카드에서 연 기록 추가(OPEN_COMPETITION_RECORD)를 저장함(#397) → 웹이 그 대회의 '결과 남기기' 배너 · 카드를 닫고
    /// 기록을 다시 확인한다(jiu-jitsu-frontend#545). competitionId는 웹이 기록 추가를 열 때 보낸 대회 id를 숫자 문자열("26")로 싣는다.
    /// 저장에 성공했을 때만, 떠 있는 웹뷰 모두에 보낸다.
    case competitionRecordSaved(competitionId: String)
    /// COMPETITION_ALERTS_ENABLED의 결과(#395). 기기 알림이 켜져 있을 때(방금 허용 포함)만 true — 웹은 true일 때만 성공 토스트를 띄운다.
    case competitionAlertsResult(requestId: String, deviceEnabled: Bool)
    /// CONTENT_ALERTS_ENABLED의 결과(#466). 모양 · 뜻은 COMPETITION_ALERTS_RESULT와 같다 — 웹은 false면 꺼짐 안내를 띄운다.
    case contentAlertsResult(requestId: String, deviceEnabled: Bool)

    private var type: String {
        switch self {
        case .authLoginSuccess: return "AUTH_LOGIN_SUCCESS"
        case .authLoginCancelled: return "AUTH_LOGIN_CANCELLED"
        case .authSessionExpired: return "AUTH_SESSION_EXPIRED"
        case .authLogout: return "AUTH_LOGOUT"
        case .backPressed: return "BACK_PRESSED"
        case .confirmDialogResult: return "CONFIRM_DIALOG_RESULT"
        case .selectSheetResult: return "SELECT_SHEET_RESULT"
        case .photosPicked: return "PHOTOS_PICKED"
        case .profileUpdated: return "PROFILE_UPDATED"
        case .userBlockChanged: return "USER_BLOCK_CHANGED"
        case .competitionRecordSaved: return "COMPETITION_RECORD_SAVED"
        case .competitionAlertsResult: return "COMPETITION_ALERTS_RESULT"
        case .contentAlertsResult: return "CONTENT_ALERTS_RESULT"
        }
    }

    private var payload: [String: Any]? {
        switch self {
        case let .authLoginSuccess(accessToken):
            return ["accessToken": accessToken]
        case .authLoginCancelled, .authSessionExpired, .authLogout, .backPressed, .profileUpdated:
            return nil
        case let .userBlockChanged(userId, blocked):
            return ["userId": userId, "blocked": blocked]
        case let .competitionRecordSaved(competitionId):
            return ["competitionId": competitionId]
        case let .competitionAlertsResult(requestId, deviceEnabled),
             let .contentAlertsResult(requestId, deviceEnabled):
            return ["requestId": requestId, "deviceEnabled": deviceEnabled]
        case let .confirmDialogResult(requestId, outcome):
            return ["requestId": requestId, "result": outcome.rawValue]
        case let .selectSheetResult(requestId, outcome):
            switch outcome {
            case let .submit(value, customText):
                var payload: [String: Any] = ["requestId": requestId, "result": "submit", "value": value]
                // 자유 입력은 입력했을 때만 싣는다(계약: customText는 선택 필드).
                if let customText { payload["customText"] = customText }
                return payload
            case .dismiss:
                return ["requestId": requestId, "result": "dismiss"]
            }
        case let .photosPicked(requestId, files):
            return [
                "requestId": requestId,
                "files": files.map { ["name": $0.name, "mimeType": $0.mimeType, "data": $0.data] }
            ]
        }
    }

    /// `window.WebBridge.receive(<jsonString>)`를 호출하는 JS 코드를 생성한다.
    /// 반환값을 `evaluateJavaScript`에 그대로 넘기면 된다. 직렬화 실패 시 nil.
    func makeJavaScript() -> String? {
        guard let envelopeJSON = makeEnvelopeJSON() else { return nil }

        // receive()의 인자는 "JSON 문자열"이다. JS 문자열 리터럴로 안전하게 내장하기 위해
        // JSON 문자열을 한 번 더 인코딩한다(따옴표/역슬래시/개행 등 자동 이스케이프).
        guard
            let literalData = try? JSONEncoder().encode(envelopeJSON),
            let literal = String(data: literalData, encoding: .utf8)
        else {
            Log.trace("WebBridge outbound JS 리터럴 생성 실패: \(type)", category: .network, level: .error)
            return nil
        }

        // WebBridge가 아직 정의되지 않았을 가능성을 방어한다(레이스/조기 호출).
        return "if (window.WebBridge && window.WebBridge.receive) { window.WebBridge.receive(\(literal)); }"
    }

    private func makeEnvelopeJSON() -> String? {
        var envelope: [String: Any] = ["type": type]
        if let payload { envelope["payload"] = payload }

        guard
            let data = try? JSONSerialization.data(withJSONObject: envelope),
            let json = String(data: data, encoding: .utf8)
        else {
            Log.trace("WebBridge envelope 직렬화 실패: \(type)", category: .network, level: .error)
            return nil
        }
        return json
    }
}

// MARK: - Outbound Envelope (전달 큐 원소)

/// View가 `evaluateJavaScript`로 실제 전달했는지 추적하기 위해 식별자를 부여한 봉투.
/// 같은 메시지가 State 재평가로 중복 전송되지 않도록 id 기준으로 관리한다.
struct WebBridgeOutboundEnvelope: Equatable, Sendable, Identifiable {
    let id: UUID
    let message: WebBridgeOutboundMessage
}
