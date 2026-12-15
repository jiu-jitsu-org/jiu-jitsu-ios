//
//  CommunityDetailFeature.swift
//  Presentation
//
//  OPEN_SUBVIEW로 열리는 게시글 상세 풀스크린 웹뷰.
//  웹이 자체 헤더(뒤로가기/알림/메뉴)를 그리므로 네이티브 크롬 없이 웹뷰만 렌더한다.
//  뒤로가기 소유권은 웹에 있다 — 이탈 가드(작성 취소 확인 등)는 웹이 끝내고 CLOSE_SUBVIEW를
//  보내며, 네이티브는 웹이 응답할 수 없는 로딩/에러 상태의 탈출구만 담당한다(#37).
//  스와이프 백은 네이티브 제스처라, 웹이 SET_LEAVE_GUARD로 '지금 닫으면 안 됨'을 알린 동안에는
//  화면을 닫지 않고 BACK_PRESSED로 웹에 넘긴다(#115).
//  CLOSE_SUBVIEW는 @Dependency(\.dismiss)로 자기 자신을 닫고,
//  중첩 OPEN_SUBVIEW·로그인 유도·로그아웃은 부모(CommunityFeature)에 위임한다.
//

import ComposableArchitecture
import CoreKit
import Foundation

@Reducer
public struct CommunityDetailFeature: Sendable {
    public init() {}

    private enum CancelID: Hashable, Sendable {
        // 연결 문제로 실패한 웹이 연결이 돌아오길 지켜봄(#396). 쌓인 화면은 스택이 화면마다 따로 나눈다.
        case connectionWatch
    }

    @ObservableState
    public struct State: Equatable, Sendable {
        // OPEN_SUBVIEW에서 검증된 동일 origin 절대 URL. 같은 글을 다른 쿼리로 다시 열 때만 바뀐다(`reload(_:url:)`).
        fileprivate(set) var url: URL
        /// 이 웹뷰가 마지막으로 알린 화면(screen_view, #425). 맨 위에 보일 때 루트 분석 리듀서가 기록한다.
        var analyticsScreen: AnalyticsEvent?
        /// 화면 이름(screen_view)을 기다리는 로드 시간(#431).
        var pendingScreenLoad: WebScreenLoad?
        // 웹 헤더 렌더 전 임시 제목(선택). 네이티브 크롬이 없어 현재는 보관만 한다.
        let title: String?
        // 같은 URL로 재시도 시 View가 reload를 인지하도록 토큰을 갱신한다.
        var loadToken: UUID = UUID()
        var isLoading: Bool = true
        // 문서 요청을 보내고 첫 응답(didCommit)을 기다리는 중. 이 동안은 웹이 아무것도 그리지 못해 빈 화면이라
        // 네이티브가 스피너를 띄운다. 첫 응답부터는 웹 스켈레톤이 로딩 모습을 맡는다(#299 이후).
        var isAwaitingFirstResponse: Bool = true
        var hasError: Bool = false
        // 연결 문제로 실패했는지와 연결이 돌아오면 한 번 다시 불러오기(#396).
        var connectionRetry = WebConnectionRetry()
        // 웹 프로세스가 죽어 글쓰기 · 수정 화면의 작성 내용이 사라짐(#352). 오류 화면에 함께 알린다.
        var hasLostDraft = false
        // 글쓰기 · 수정으로 연 웹뷰의 프로세스가 죽음(#352). 등록 뒤엔 같은 웹뷰가 상세로 바뀌어(router.replace)
        // 다시 불러오면 처음 연 글쓰기 주소가 빈 화면으로 열려 같은 글을 또 올리게 될 수 있어, 재시도 없이 뒤로가기만 둔다.
        var hidesRetry = false
        // 키보드가 떠 있음(댓글 · 답글을 쓰는 중). 보고 있는 글의 푸시로 다시 불러오지 않는다 —
        // 웹은 쓰던 글자만 되살리고 답글 대상은 잊어 일반 댓글로 올라간다(#383). 당겨서 새로고침과 같은 기준(#432).
        var isKeyboardVisible = false
        // 웹이 PAGE_READY를 보내 웹 헤더의 뒤로가기와 BACK_PRESSED 응답이 살아 있음(#352).
        // 404 · 오류 화면은 보내지 않는다 — 그런 화면에서 스와이프를 웹에 넘기면 아무도 답하지 않아 갇힌다.
        var isPageReady = false
        // 스스로 닫기 시작함(뒤로가기·CLOSE_SUBVIEW). 닫힘 애니메이션 동안 살아 있는 웹뷰가
        // 늦은 로딩 완료를 보내지 않도록 dismiss 전에 웹뷰를 먼저 멈춘다(#152).
        var isClosing = false

        // 서브뷰 생성 시점의 access token. WEBVIEW_READY 핸드셰이크 때 초기 로그인 상태를 동기화한다.
        // (세션 연속성은 공유 쿠키가 보장하고, 토큰 주입은 웹 JS 상태 동기화용 보조 채널이다.)
        var accessToken: String?
        // 네이티브 → 웹으로 보낼 브릿지 메시지 대기열.
        var outbox: [WebBridgeOutboundEnvelope] = []

        // 웹이 요청한 확인 알럿/선택 시트(표시 중이면 non-nil). 상세는 이미 풀스크린이라
        // CommunityDetailView가 로컬로 그려도 GNB·탭바까지 덮인다. 한 번에 하나만 표시한다.
        var pendingConfirmDialog: ConfirmDialogPayload?
        var pendingSelectSheet: SelectSheetPayload?
        // 웹이 요청한 사진 선택(글쓰기 '앨범에서 선택'). 피커가 닫힌 뒤에도 사진 변환을 마치고
        // 회신할 때까지 남아 있어, 그 사이에 온 다른 다이얼로그 요청을 막는다.
        var pendingPhotoPick: PickPhotosPayload?
        var isPhotoPickerPresented = false
        // 웹이 연 운영정책 등 `/policies/` 문서(#580). 스택에 쌓지 않고 이 화면 위에 설정과 같은 닫기 덮개로 띄워,
        // 닫으면 같은 웹뷰(쓰던 글)로 돌아온다.
        @Presents var termsWebCover: TermsWebViewFeature.State?

        // 웹이 '지금 스와이프 백으로 바로 닫으면 안 됨'을 알린 상태(SET_LEAVE_GUARD로 토글, #115).
        // 글쓰기·수정은 웹이 알리기 전까지 true로 둔다 — 이 메시지를 안 보내는 구 웹에서도
        // 스와이프가 이탈 확인을 우회해 작성 내용을 잃지 않게 하려는 것(#82와 같은 동작).
        var leaveGuardEnabled: Bool

        // 하단 탭의 첫 화면으로 띄운 웹(대회 탭, #240). 닫을 곳이 없어 CLOSE_SUBVIEW·뒤로가기로 닫지 않는다.
        let isTabRoot: Bool
        // 이 웹뷰가 window.AppBridgeCapabilities로 알릴 '사전 확인형' 메시지. 처리하는 화면만 넣는다.
        let capabilities: [WebBridgeCapability]
        // 진입 시간 측정의 시작 시각·경로(#298). 위에 쌓이는 화면만 재므로 탭 첫 화면은 nil.
        // 화면 속도(screen_load, #431)도 여기서부터 재므로 출시 빌드에서도 잡는다 — 단계별 로그는 WebEntryTrace가 Debug·Beta에서만 남긴다.
        var entryOrigin: WebEntryTrace.Origin?

        public init(url: URL, title: String? = nil, accessToken: String? = nil) {
            self.init(url: url, title: title, accessToken: accessToken, isTabRoot: false, capabilities: [.pickPhotos])
        }

        init(
            url: URL,
            title: String? = nil,
            accessToken: String? = nil,
            isTabRoot: Bool,
            capabilities: [WebBridgeCapability]
        ) {
            self.url = url
            self.title = title
            self.accessToken = accessToken
            self.leaveGuardEnabled = Self.isWriteOrEditScreen(url)
            self.isTabRoot = isTabRoot
            self.capabilities = capabilities
            self.entryOrigin = isTabRoot ? nil : WebEntryTrace.Origin()
        }

        /// 글쓰기(`/community/write`)·글 수정(`/community/{id}/edit`) 화면인지.
        /// 웹이 이탈 확인('작성 취소'/'수정 취소') 후 CLOSE_SUBVIEW로 닫는 화면이라 가드 기본값을 켠다.
        static func isWriteOrEditScreen(_ url: URL) -> Bool {
            let segments = url.pathComponents.filter { $0 != "/" }
            guard segments.first == "community" else { return false }
            return segments == ["community", "write"]
                || (segments.count == 3 && segments[2] == "edit")
        }

        /// 스와이프 백을 막고 BACK_PRESSED로 넘길지.
        /// 로딩/에러 중엔 오버레이가 웹을 덮어 작성 내용이 있을 수 없고 웹이 BACK_PRESSED에 응답하지도
        /// 못하므로, 가드와 무관하게 스와이프로 닫히게 둔다(오버레이 뒤로가기 `backTapped`와 같은 기준).
        /// 페이지가 PAGE_READY를 보내기 전(404 · 오류 화면 포함)도 응답할 웹이 없어 막지 않는다(#352).
        var blocksSwipeBack: Bool {
            leaveGuardEnabled && isPageReady && !isLoading && !hasError
        }
    }

    public enum Action: Sendable {
        case view(ViewAction)
        case `internal`(InternalAction)
        case delegate(DelegateAction)
        case termsWebCover(PresentationAction<TermsWebViewFeature.Action>)

        public enum ViewAction: Sendable {
            case retryTapped
            // 화면이 사용자에게 보이게 됨 · 가려짐(다른 탭 · 위에 쌓인 화면 · 백그라운드). 보일 때만 연결을 지켜본다(#396).
            case visibilityChanged(Bool)
            // 로딩/에러 오버레이의 뒤로가기 탭. 웹이 응답할 수 없는 상태에서만 노출되므로
            // 가드를 묻지 않고 직접 닫는다(정상 화면의 뒤로가기는 웹 헤더가 CLOSE_SUBVIEW로 처리).
            case backTapped
            // 가드 중 스와이프 백 시도 — 제스처는 막혔고, 웹에 BACK_PRESSED를 넘긴다(#115).
            case swipeBackBlocked

            // MARK: 브릿지 다이얼로그 결과
            case confirmDialogButtonTapped(ConfirmDialogOutcome)
            case confirmDialogDismissed
            case selectSheetSubmitted(value: String, customText: String?)
            case selectSheetDismissed
            // 피커에서 선택(또는 취소)을 마쳐 피커를 닫는다. 결과는 변환 후 photosPicked로 온다.
            case photoPickerFinished
            case photosPicked([PickedPhoto])
            // 피커가 선택 없이 닫힘(아래로 쓸어내리기 등).
            case photoPickerDismissed
        }

        public enum InternalAction: Sendable {
            case loadingStarted
            case loadingCommitted
            // 당겨서 새로고침 시작. 대회 탭 첫 화면의 누름 기록(#432)만 본다.
            case refreshStarted
            case loadingFinished
            case loadingFailed(WebLoadFailure)
            // 연결 문제로 실패한 뒤 연결이 돌아옴(#396) → 한 번 저절로 다시 불러온다.
            case connectionRestored
            case screenLoadMeasured(WebScreenLoad)
            case webProcessTerminated
            case keyboardVisibilityChanged(Bool)
            // 웹뷰가 AppBridge로 보내온 인바운드 메시지(WKScriptMessageHandler 경유).
            case bridgeMessageReceived(WebBridgeInboundMessage)
            // View가 outbox의 메시지를 evaluateJavaScript로 전달 완료했음을 통지.
            case outboundDelivered(id: UUID)
            // COMPETITION_ALERTS_ENABLED를 받고 기기 알림 상태를 봄(#395). requestId가 있으면 이 웹에 답한다.
            case competitionAlertsChecked(requestId: String?, DeviceNotificationCheck)
            // CONTENT_ALERTS_ENABLED(글 · 밸런스 게임 종)를 받고 기기 알림 상태를 봄(#466). 이 웹에 늘 답한다.
            case contentAlertsChecked(requestId: String, DeviceNotificationCheck)
        }

        public enum DelegateAction: Sendable {
            // 상세 안에서의 중첩 OPEN_SUBVIEW → 부모가 스택/모달에 쌓는다.
            case openSubviewRequested(OpenSubviewPayload)
            // 비로그인 행위 → 부모가 로그인 유도 알럿/모달을 띄운다.
            case loginPromptRequested(reason: String?)
            case loginModalRequested(reason: String?)
            // 웹 주도 로그아웃 요청 → 부모가 네이티브 로그아웃을 수행한다.
            case logoutRequested
            // 웹뷰 토큰 만료 → 부모가 네이티브 refresh로 갱신 후 결과를 웹에 전파한다.
            case tokenRefreshRequested
            // 내 글·댓글의 작성자 탭(OPEN_USER_PROFILE isMe) → 부모가 하단 탭을 MY로 바꾼다. (#116)
            case myTabRequested
            // 다른 회원의 작성자 탭(OPEN_USER_PROFILE, isMe=false) → 부모가 그 회원의 프로필을 같은 스택에 쌓는다. (#116)
            case userProfileRequested(userId: Int)
            // 대회 상세의 '커뮤니티에서 더 보기'(OPEN_HOME_FEED) → 부모가 대회 스택을 닫고 홈 탭으로 바꾼다. (#250)
            // 대회 이야기 '모두 보기'는 대회 번호를 함께 넘겨 홈 피드가 그 대회 글만 보이게 한다. (#437)
            // 글 상세의 카테고리 이름은 카테고리 번호를 넘겨 홈 피드를 그 카테고리 탭으로 연다. (#480)
            case homeFeedRequested(HomeFeedFilter?)
            // 끝난 대회의 '내 기록에 남기기'(OPEN_COMPETITION_RECORD) → 부모가 이름·연도를 채운 대회 기록 추가를 연다. (#250)
            case competitionRecordRequested(OpenCompetitionRecordPayload)
            // 관심 대회 '알림 받기' · 상세 종(COMPETITION_ALERTS_ENABLED), 글 · 밸런스 게임 종(CONTENT_ALERTS_ENABLED)의 기기 알림 상태 →
            // 부모가 AppTab까지 올려 꺼짐 안내 · 토큰 등록을 맡긴다. 안내 본문은 어디서 왔는지로 고른다(#564). 웹에 답은 이 화면이 이미 했다. (#257 · #395 · #466)
            case deviceAlertsChecked(DeviceNotificationCheck, DeviceAlertTopic)
            // 대회 목록 맨 위 색(COMPETITION_HEADER_TINT) → 대회 탭이 머리줄을 그 색으로 칠한다. nil이면 기본색.
            case competitionHeaderTintChanged(hex: String?)
            // 글 · 댓글 등록 성공 · 밸런스 게임 투표(CONTENT_CREATED) → 어느 탭이든 부모가 AppTab까지 올려 알림 권한 안내를 정한다. (#333 · #543)
            case contentCreated(ContentCreatedKind)
        }
    }

    /// 부모(CommunityFeature)가 세션 변화를 상세 웹뷰에도 전파하기 위한 명령.
    /// 상세 웹뷰는 리스트와 다른 WKWebView라, 토큰 갱신/만료 시 별도로 동기화해야 한다.
    public enum SessionUpdate: Sendable, Equatable {
        case loggedIn(accessToken: String)
        /// AUTH_TOKEN_REFRESH_REQUEST에 대한 갱신 성공 응답. `loggedIn`(수동 동기화)과 달리
        /// 토큰 값이 같아도 반드시 웹에 회신한다 — 요청한 웹뷰가 응답을 기다리고 있기 때문이다.
        case tokenRefreshed(accessToken: String)
        /// 로그인 안내를 닫음. 상세 웹이 보관한 행위(좋아요 등)를 버리지 않으면 나중에 다른 곳에서 로그인할 때 실행된다.
        case loginCancelled
        case loggedOut
        case sessionExpired
        /// MY에서 프로필을 저장함 — 세션 변화는 아니지만 열린 웹뷰 모두에 알리는 같은 통로를 쓴다.
        case profileUpdated
        /// 남의 프로필에서 회원을 차단·해제함(#328) — PROFILE_UPDATED와 같은 통로로 열린 웹뷰 모두에 알린다.
        case userBlockChanged(userId: Int, blocked: Bool)
        /// 대회 상세에서 연 기록 추가를 저장함(#397) — 같은 통로로 열린 웹뷰 모두에 COMPETITION_RECORD_SAVED를 알린다.
        case competitionRecordSaved(competitionId: String)
    }

    @Dependency(\.dismiss) var dismiss
    @Dependency(\.analyticsClient) var analyticsClient
    @Dependency(\.notificationPermissionClient) var notificationPermissionClient
    @Dependency(\.firebaseClient) var firebaseClient
    @Dependency(\.networkPathClient) var networkPathClient
    @Dependency(\.continuousClock) var clock

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
            case .view(.retryTapped):
                Self.reload(&state)
                return .none

            case let .view(.visibilityChanged(isVisible)):
                state.connectionRetry.screenVisibilityChanged(isVisible)
                return .none

            case .internal(.connectionRestored):
                guard state.connectionRetry.isWatchingConnection, !state.isClosing, !state.hidesRetry else { return .none }
                Log.trace("연결이 돌아와 다시 불러옴: \(state.url.path)", category: .network, level: .info)
                Self.reload(&state)
                state.connectionRetry.autoReloaded()
                return .none

            case .view(.backTapped):
                guard !state.isTabRoot else { return .none }
                state.isClosing = true
                return .run { _ in await self.dismiss() }

            case .view(.swipeBackBlocked):
                // 확인 알럿·선택 시트가 이미 떠 있으면 웹은 그 응답을 기다리는 중이다. 여기서 또 넘기면
                // 웹이 이탈 확인을 다시 요청해 중복 요청(즉시 dismiss 회신)만 쌓이므로 보내지 않는다.
                guard
                    state.blocksSwipeBack,
                    state.pendingConfirmDialog == nil,
                    state.pendingSelectSheet == nil
                else { return .none }
                Self.enqueue(.backPressed, into: &state)
                return .none

            // MARK: - 브릿지 다이얼로그 결과 (→ 웹 회신)

            case let .view(.confirmDialogButtonTapped(outcome)):
                guard let pending = state.pendingConfirmDialog else { return .none }
                state.pendingConfirmDialog = nil
                Self.enqueue(.confirmDialogResult(requestId: pending.requestId, outcome: outcome), into: &state)
                return .none

            case .view(.confirmDialogDismissed):
                guard let pending = state.pendingConfirmDialog else { return .none }
                state.pendingConfirmDialog = nil
                Self.enqueue(.confirmDialogResult(requestId: pending.requestId, outcome: .dismiss), into: &state)
                return .none

            case let .view(.selectSheetSubmitted(value, customText)):
                guard let pending = state.pendingSelectSheet else { return .none }
                state.pendingSelectSheet = nil
                Self.enqueue(
                    .selectSheetResult(requestId: pending.requestId, outcome: .submit(value: value, customText: customText)),
                    into: &state
                )
                return .none

            case .view(.selectSheetDismissed):
                guard let pending = state.pendingSelectSheet else { return .none }
                state.pendingSelectSheet = nil
                Self.enqueue(.selectSheetResult(requestId: pending.requestId, outcome: .dismiss), into: &state)
                return .none

            case .view(.photoPickerFinished):
                state.isPhotoPickerPresented = false
                return .none

            case let .view(.photosPicked(files)):
                guard let pending = state.pendingPhotoPick else { return .none }
                state.pendingPhotoPick = nil
                state.isPhotoPickerPresented = false
                Self.enqueue(.photosPicked(requestId: pending.requestId, files: files), into: &state)
                return .none

            case .view(.photoPickerDismissed):
                // 피커가 선택을 마치며 스스로 닫힌 경우(photoPickerFinished 이후)는 결과가 곧 오므로 무시한다.
                guard state.isPhotoPickerPresented, let pending = state.pendingPhotoPick else { return .none }
                state.pendingPhotoPick = nil
                state.isPhotoPickerPresented = false
                Self.enqueue(.photosPicked(requestId: pending.requestId, files: []), into: &state)
                return .none

            case .internal(.loadingStarted):
                state.isLoading = true
                state.isAwaitingFirstResponse = true
                state.hasError = false
                state.connectionRetry.loadStarted()
                state.hasLostDraft = false
                state.isPageReady = false
                // 문서를 새로 불러오면 직전 페이지의 가드는 의미가 없다. 웹은 언마운트 때 false를 보내지만
                // 페이지 자체가 교체될 땐 그 정리가 돌지 않아, 남은 true가 BACK_PRESSED에 답하지 않는 페이지의
                // 스와이프를 계속 막을 수 있다. 새 페이지가 다시 알려 줄 때까지 처음 열 때의 기본값으로 되돌린다.
                state.leaveGuardEnabled = State.isWriteOrEditScreen(state.url)
                return .none

            case .internal(.loadingCommitted):
                state.isAwaitingFirstResponse = false
                return .none

            case .internal(.refreshStarted):
                return .none

            case .internal(.loadingFinished):
                state.isLoading = false
                state.isAwaitingFirstResponse = false
                state.hasError = false
                state.connectionRetry.loadSucceeded()
                return .none

            case let .internal(.loadingFailed(failure)):
                state.isLoading = false
                state.isAwaitingFirstResponse = false
                state.hasError = true
                state.connectionRetry.loadFailed(failure)
                WebAnalytics.loadFailed(failure, client: analyticsClient)
                return .none

            case let .internal(.screenLoadMeasured(load)):
                WebAnalytics.screenLoadMeasured(
                    load,
                    lastScreen: state.analyticsScreen,
                    pendingLoad: &state.pendingScreenLoad,
                    client: analyticsClient
                )
                return .none

            case let .internal(.keyboardVisibilityChanged(isVisible)):
                state.isKeyboardVisible = isVisible
                return .none

            case .internal(.webProcessTerminated):
                // 이미 오류 화면이면 사용자가 새로 본 오류가 아니다.
                if !state.hasError { WebAnalytics.loadFailed(.processTerminated, client: analyticsClient) }
                // 죽은 웹은 BACK_PRESSED에도, 떠 있는 알럿 · 시트 결과에도 답하지 않는다 — 가드를 풀고 오류 화면(뒤로가기 · 재시도)으로 돌린다.
                // 쓰던 내용이 있었는지는 처음 연 주소가 아니라 가드로 본다 — 등록 뒤 상세로 바뀌었거나 빈 글쓰기면 웹이 가드를 껐다.
                state.hasLostDraft = state.leaveGuardEnabled && state.isPageReady
                state.hidesRetry = State.isWriteOrEditScreen(state.url)
                state.leaveGuardEnabled = false
                state.isPageReady = false
                state.isLoading = false
                state.isAwaitingFirstResponse = false
                state.hasError = true
                state.connectionRetry.loadFailed(.processTerminated)
                state.pendingConfirmDialog = nil
                state.pendingSelectSheet = nil
                state.pendingPhotoPick = nil
                state.isPhotoPickerPresented = false
                return .none

            // MARK: - Web Bridge (인바운드)

            case let .internal(.bridgeMessageReceived(message)):
                switch message {
                case .webViewReady:
                    return Self.syncSessionOnReady(into: &state)

                case .pageReady:
                    // 페이지가 그려졌으면 그림·글꼴을 다 받기(didFinish) 전에 덮개를 걷는다(#261).
                    // 웹 헤더의 뒤로가기와 BACK_PRESSED 응답도 이 시점엔 살아 있어 가드를 다시 켜도 막히지 않는다.
                    // 오류 화면 중엔 늦게 온 신호로 탈출용 뒤로가기를 거두지 않는다.
                    guard !state.hasError else { return .none }
                    state.isLoading = false
                    state.isPageReady = true
                    return .none

                case let .openSubview(payload):
                    // 동일 origin이 아니거나 URL을 만들 수 없으면 무시한다(세션 쿠키 유출 방지).
                    guard
                        let target = URL(string: payload.url),
                        WebOrigin.isSameOrigin(target, as: state.url)
                    else {
                        Log.trace("상세 OPEN_SUBVIEW 무시(잘못된 URL/교차 출처): \(payload.url)", category: .network, level: .error)
                        return .none
                    }
                    // 탭 첫 화면(대회 탭)은 CommunityDetailView가 아니라 웹뷰를 직접 그려 덮개를 띄울 곳이 없다 — 지금처럼 부모에 넘긴다.
                    if !state.isTabRoot, let policyURL = Self.policyCoverURL(target) {
                        // 덮개 · 알럿 · 시트 · 사진 피커가 이미 떠 있으면 두 표시가 겹치지 않게 버린다(연타 포함).
                        guard state.termsWebCover == nil, !Self.hasPendingBridgeSurface(state) else {
                            Log.trace("상세 OPEN_SUBVIEW 무시(다른 표시 중): \(payload.url)", category: .view, level: .info)
                            return .none
                        }
                        state.termsWebCover = TermsWebViewFeature.State(url: policyURL)
                        return .none
                    }
                    return .send(.delegate(.openSubviewRequested(payload)))

                case .closeSubview:
                    // 자기 자신(최상단 서브뷰)을 닫는다. 스택 push면 pop, 모달이면 dismiss된다.
                    guard !state.isTabRoot else {
                        Log.trace("탭 첫 화면 웹의 CLOSE_SUBVIEW 무시", category: .network, level: .info)
                        return .none
                    }
                    state.isClosing = true
                    return .run { _ in await self.dismiss() }

                case let .setLeaveGuard(enabled):
                    state.leaveGuardEnabled = enabled
                    return .none

                case let .showConfirmDialog(payload):
                    return Self.presentConfirmDialog(payload, into: &state)

                case let .showSelectSheet(payload):
                    return Self.presentSelectSheet(payload, into: &state)

                case let .pickPhotos(payload):
                    // 사진 고르기를 알리지 않은 웹뷰(대회 목록)는 피커를 띄우지 않아, 빈 결과로 바로 회신한다 —
                    // 받아 두면 대기 표시가 남아 이후 확인 알럿·선택 시트가 모두 막힌다.
                    guard state.capabilities.contains(.pickPhotos) else {
                        Self.enqueue(.photosPicked(requestId: payload.requestId, files: []), into: &state)
                        return .none
                    }
                    return Self.presentPhotoPicker(payload, into: &state)

                case let .authLoginPrompt(reason):
                    return .send(.delegate(.loginPromptRequested(reason: reason)))

                case let .authLoginModal(reason):
                    return .send(.delegate(.loginModalRequested(reason: reason)))

                case .authLogoutRequest:
                    return .send(.delegate(.logoutRequested))

                case .authTokenRefresh:
                    // 상세 웹뷰 토큰 만료 → 네이티브 갱신 위임. 결과는 부모가 SessionUpdate로 다시 내려준다.
                    // (갱신 성공은 `.tokenRefreshed`, 갱신 불가는 `.sessionExpired`로 이 웹뷰에도 전파된다)
                    return .send(.delegate(.tokenRefreshRequested))

                case let .openUserProfile(payload):
                    guard payload.isMe else {
                        return .send(.delegate(.userProfileRequested(userId: payload.userId)))
                    }
                    return .send(.delegate(.myTabRequested))

                case let .openHomeFeed(filter):
                    // 지원을 알린 웹뷰(대회 상세)만 보낸다. 알리지 않은 웹뷰에서 오면 받을 곳이 없어 무시한다.
                    guard state.capabilities.contains(.openHomeFeed) else {
                        Log.trace("OPEN_HOME_FEED 무시(capability 미지원 웹뷰)", category: .network, level: .info)
                        return .none
                    }
                    return .send(.delegate(.homeFeedRequested(filter)))

                case let .openCompetitionRecord(payload):
                    guard state.capabilities.contains(.openCompetitionRecord) else {
                        Log.trace("OPEN_COMPETITION_RECORD 무시(capability 미지원 웹뷰)", category: .network, level: .info)
                        return .none
                    }
                    return .send(.delegate(.competitionRecordRequested(payload)))

                case let .competitionAlertsEnabled(competitionId, requestId):
                    // 웹은 앱 안이면 늘 보낸다(홈 피드의 대회 카드·글 상세·알림함·대회 화면). 결과를 기다리는 웹에 답해야 해서
                    // 기기 알림은 이 화면이 보고, 안내 · 토큰 등록은 어느 탭이든 부모가 AppTab까지 올린다(#395).
                    return checkCompetitionAlerts(competitionId: competitionId, requestId: requestId)

                case let .contentAlertsEnabled(contentId, requestId):
                    // 글 · 밸런스 게임 상세의 알림 종(#466 · jiu-jitsu-frontend#633). 대회 쪽과 같이 이 웹에 답하고 부모가 안내한다.
                    return checkContentAlerts(contentId: contentId, requestId: requestId)

                case let .contentCreated(kind):
                    return .send(.delegate(.contentCreated(kind)))

                case let .competitionHeaderTint(hex):
                    // 대회 탭 목록 웹만 알린다. 다른 웹뷰에서 오면 칠할 머리줄이 없어 무시한다.
                    guard state.capabilities.contains(.competitionHeaderTint) else { return .none }
                    return .send(.delegate(.competitionHeaderTintChanged(hex: hex)))

                case let .analyticsEvent(event):
                    WebAnalytics.receive(event, lastScreen: &state.analyticsScreen, client: analyticsClient)
                    WebAnalytics.logPendingScreenLoad(after: event, pendingLoad: &state.pendingScreenLoad, client: analyticsClient)
                    return .none

                case .setSheetOpen, .setTopGlass:
                    // BridgeWebView가 받아 탭 바 · 머리줄 바탕만 바꾼다(#314). 여기까지 오지 않는다.
                    return .none

                case .homeHeaderTint:
                    // 홈 리스트 웹만 알리는 신호라 쌓인 웹에서는 오지 않아야 한다. 칠할 머리줄이 없어 무시한다.
                    return .none

                case let .unknown(type):
                    Log.trace("WebBridge 미지원 메시지 무시: \(type)", category: .network, level: .info)
                    return .none
                }

            case let .internal(.outboundDelivered(id)):
                state.outbox.removeAll { $0.id == id }
                return .none

            case let .internal(.competitionAlertsChecked(requestId, check)):
                if let requestId {
                    Self.enqueue(.competitionAlertsResult(requestId: requestId, deviceEnabled: check.isEnabled), into: &state)
                }
                return .send(.delegate(.deviceAlertsChecked(check, .competition)))

            case let .internal(.contentAlertsChecked(requestId, check)):
                Self.enqueue(.contentAlertsResult(requestId: requestId, deviceEnabled: check.isEnabled), into: &state)
                // 꺼짐 안내(로그인 동안 한 번, 대회와 같이 센다) · 토큰 등록은 대회 알림과 같은 경로로 AppTab이 맡는다(#466).
                // 안내 본문은 대회 마감이 아니라 새 소식으로 고른다(#564).
                return .send(.delegate(.deviceAlertsChecked(check, .content)))

            case .termsWebCover(.presented(.delegate(.didClose))):
                state.termsWebCover = nil
                return .none

            case .delegate, .termsWebCover:
                return .none
            }
        }
        .ifLet(\.$termsWebCover, action: \.termsWebCover) {
            TermsWebViewFeature()
        }
        .onChange(of: { $0.connectionRetry.isWatchingConnection }) { _, isWatching in
            Reduce { _, _ in
                WebConnectionRetry.watchEffect(
                    isWatching: isWatching,
                    id: CancelID.connectionWatch,
                    networkPathClient: networkPathClient,
                    clock: clock,
                    restored: .internal(.connectionRestored)
                )
            }
        }
    }

    /// 같은 출처의 `/policies/` 문서면 덮개로 열 주소(#580). 아니면 nil.
    /// `view` 쿼리를 뺀다 — 웹은 `?view=subview`일 때 뒤로가기 앱바를 그리는데(안드로이드 서브뷰용),
    /// 덮개는 하단 닫기 버튼이 있어 설정에서 연 약관과 같은 모양이어야 한다.
    static func policyCoverURL(_ target: URL) -> URL? {
        guard
            target.path.hasPrefix("/policies/"),
            var components = URLComponents(url: target, resolvingAgainstBaseURL: false)
        else { return nil }
        let queryItems = components.queryItems?.filter { $0.name != "view" } ?? []
        components.queryItems = queryItems.isEmpty ? nil : queryItems
        return components.url
    }

    /// 같은 주소를 처음부터 다시 불러온다 — 다시 시도 버튼, 보고 있는 글의 푸시 · 링크(#383).
    /// 쓰던 댓글은 웹이 이 웹뷰의 sessionStorage에 들고 있다가 되살린다.
    /// 재시도 없이 뒤로가기만 두는 화면(#352)은 다시 불러오면 글쓰기 주소가 빈 화면으로 열려 건드리지 않는다.
    /// `url`을 주면 그 주소로 불러온다 — 같은 글이라도 댓글 푸시는 `?commentId=`가 달라 웹이 보여 줄 댓글이 바뀐다(#436).
    static func reload(_ state: inout State, url: URL? = nil) {
        guard !state.hidesRetry else { return }
        if let url { state.url = url }
        state.hasError = false
        state.connectionRetry.reset()
        state.hasLostDraft = false
        state.isLoading = true
        state.isAwaitingFirstResponse = true
        state.loadToken = UUID()
    }

    /// 부모가 전파한 세션 변화를 상세 웹뷰 상태에 반영한다.
    static func apply(_ update: SessionUpdate, into state: inout State) {
        switch update {
        case let .loggedIn(accessToken):
            guard state.accessToken != accessToken else { return }
            state.accessToken = accessToken
            enqueueLoginSuccess(accessToken: accessToken, into: &state)
        case let .tokenRefreshed(accessToken):
            // 갱신 응답은 값이 같아도 회신한다. 이 웹뷰가 AUTH_TOKEN_REFRESH_REQUEST를 보내고
            // 응답을 기다리는 중일 수 있어, 중복 제거로 삼키면 타임아웃까지 복구 화면에 머문다.
            state.accessToken = accessToken
            WebBridge.logEvent("토큰 갱신 완료 → AUTH_LOGIN_SUCCESS(갱신 후 토큰) 회신", source: .detail(state.url))
            enqueueLoginSuccess(accessToken: accessToken, into: &state)
        case .loginCancelled:
            enqueue(.authLoginCancelled, into: &state)
        case .loggedOut:
            state.accessToken = nil
            enqueue(.authLogout, into: &state)
        case .sessionExpired:
            state.accessToken = nil
            enqueue(.authSessionExpired, into: &state)
        case .profileUpdated:
            enqueue(.profileUpdated, into: &state)
        case let .userBlockChanged(userId, blocked):
            enqueue(.userBlockChanged(userId: userId, blocked: blocked), into: &state)
        case let .competitionRecordSaved(competitionId):
            enqueue(.competitionRecordSaved(competitionId: competitionId), into: &state)
        }
    }

    /// 웹 요청으로 띄운 네이티브 표면(알럿·시트·사진 피커)이 있는지. 한 번에 하나만 띄운다.
    private static func hasPendingBridgeSurface(_ state: State) -> Bool {
        state.pendingConfirmDialog != nil || state.pendingSelectSheet != nil || state.pendingPhotoPick != nil
    }

    /// 확인 알럿 표시 요청 처리. 이미 다이얼로그가 떠 있으면 새 요청은 즉시 dismiss로 회신한다.
    private static func presentConfirmDialog(_ payload: ConfirmDialogPayload, into state: inout State) -> Effect<Action> {
        guard !hasPendingBridgeSurface(state) else {
            enqueue(.confirmDialogResult(requestId: payload.requestId, outcome: .dismiss), into: &state)
            return .none
        }
        state.pendingConfirmDialog = payload
        return .none
    }

    /// 선택 시트 표시 요청 처리(동시 표시 방지는 presentConfirmDialog와 동일).
    private static func presentSelectSheet(_ payload: SelectSheetPayload, into state: inout State) -> Effect<Action> {
        guard !hasPendingBridgeSurface(state) else {
            enqueue(.selectSheetResult(requestId: payload.requestId, outcome: .dismiss), into: &state)
            return .none
        }
        state.pendingSelectSheet = payload
        return .none
    }

    /// 사진 피커 표시 요청 처리. 띄울 수 없으면(다른 표면 표시 중·남은 자리 없음) 빈 결과로 바로 회신한다.
    /// limit이 0이면 PHPicker는 '무제한'으로 해석하므로 그대로 열면 안 된다.
    private static func presentPhotoPicker(_ payload: PickPhotosPayload, into state: inout State) -> Effect<Action> {
        guard !hasPendingBridgeSurface(state), payload.limit > 0 else {
            enqueue(.photosPicked(requestId: payload.requestId, files: []), into: &state)
            return .none
        }
        state.pendingPhotoPick = payload
        state.isPhotoPickerPresented = true
        return .none
    }

    /// 기기 알림 상태를 본다. 아직 묻지 않았으면 시스템 권한 창의 답까지 기다린다(#395).
    private func checkCompetitionAlerts(competitionId: Int?, requestId: String?) -> Effect<Action> {
        Log.trace("관심 대회 알림 켬: competitionId=\(competitionId.map(String.init) ?? "-")", category: .view, level: .info)
        return .run { send in
            let check = await DeviceNotificationCheck.current(permission: notificationPermissionClient, firebase: firebaseClient)
            await send(.internal(.competitionAlertsChecked(requestId: requestId, check)))
        }
    }

    /// 글 · 밸런스 게임 종을 켰을 때 기기 알림 상태를 본다 — 대회 쪽과 같다(#466).
    private func checkContentAlerts(contentId: Int?, requestId: String) -> Effect<Action> {
        Log.trace("글 알림 켬: contentId=\(contentId.map(String.init) ?? "-")", category: .view, level: .info)
        return .run { send in
            let check = await DeviceNotificationCheck.current(permission: notificationPermissionClient, firebase: firebaseClient)
            await send(.internal(.contentAlertsChecked(requestId: requestId, check)))
        }
    }

    /// 아웃바운드 메시지를 식별자와 함께 대기열에 추가한다.
    private static func enqueue(_ message: WebBridgeOutboundMessage, into state: inout State) {
        state.outbox.append(WebBridgeOutboundEnvelope(id: UUID(), message: message))
    }

    /// AUTH_LOGIN_SUCCESS를 큐에 넣는다.
    private static func enqueueLoginSuccess(accessToken: String, into state: inout State) {
        enqueue(.authLoginSuccess(accessToken: accessToken), into: &state)
    }

    /// WEBVIEW_READY 핸드셰이크에서 초기 로그인 상태를 동기화한다.
    ///
    /// 만료된 토큰은 절대 주입하지 않는다. 웹은 이 재주입과 AUTH_TOKEN_REFRESH_REQUEST의 응답을
    /// 같은 메시지(AUTH_LOGIN_SUCCESS)로 받아 구분할 수 없어, 만료 토큰을 주입하면 "갱신됐다"고
    /// 판단하고 같은 토큰으로 재조회하다 403(A0003)으로 복구에 실패한다. (#26)
    /// 서브뷰는 SSR이라 이 경로를 가장 먼저 밟는다 — 만료면 주입 대신 네이티브 갱신을 먼저 태우고
    /// 그 결과를 AUTH_LOGIN_SUCCESS(새 토큰) 또는 AUTH_SESSION_EXPIRED로 회신한다.
    private static func syncSessionOnReady(into state: inout State) -> Effect<Action> {
        guard let accessToken = state.accessToken else {
            // 게스트로 바뀔 때 보낸 AUTH_LOGOUT을 놓친 웹(로딩 중 · 오류 · 다시 뜬 웹)도 비로그인으로 맞춘다(#372).
            // 웹은 이미 비로그인이던 화면에 온 로그아웃은 다시 읽지 않는다.
            WebBridge.logEvent("WEBVIEW_READY: 게스트 → AUTH_LOGOUT으로 남은 세션 정리", source: .detail(state.url))
            enqueue(.authLogout, into: &state)
            return .none
        }
        guard !JWTDecoder.isExpired(accessToken) else {
            WebBridge.logEvent("WEBVIEW_READY: accessToken 만료 → 재주입 보류, 네이티브 갱신 요청", source: .detail(state.url))
            return .send(.delegate(.tokenRefreshRequested))
        }
        enqueueLoginSuccess(accessToken: accessToken, into: &state)
        return .none
    }
}
