//
//  AppTabFeature.swift
//  Presentation
//
//  Created by suni on 12/7/25.
//

import Foundation
import UIKit
import ComposableArchitecture
import DesignSystem
import Domain
import CoreKit

@Reducer
public struct AppTabFeature: Sendable {
    public init() {}

    enum CancelID: Hashable, Sendable {
        // 401 인터셉터가 방송하는 세션 이벤트 구독. AppTab 생명주기 동안만 유지한다.
        case sessionObserver
        // 관심 대회 알림 켜기(#257) · 알림 권한 안내(#333) — 권한 창을 기다리는 동안 로그아웃되면 이전 계정으로 FCM을 등록하지 않게 끊는다.
        case notificationPermission
        // 알림 권한 안내(#333 · #543)를 띄우기까지 기다리는 동안. 위 권한 창과 따로 둔다 — 투표 신호는 서버 응답 뒤 늦게 와서,
        // 같은 ID면 [알림 받기]로 띄운 권한 창을 기다리던 Effect를 끊어 허용해도 푸시 등록이 빠진다.
        case notificationPromptSchedule
        // FCM 토큰 교체 구독(#332). AppTab 생명주기 동안만 유지한다.
        case tokenRefreshObserver
        // 앱 복귀·토큰 교체 때 기기 토큰 서버 등록(#332). 로그아웃하면 이전 계정으로 등록하지 않게 끊는다.
        case deviceTokenSync
        // 웹뷰 위임 토큰 갱신. 로그아웃 · 세션 만료 · 탈퇴 때 끊어 이전 계정 토큰이 웹으로 가지 않게 한다(#372).
        case webTokenRefresh
        // 탭 화면 토스트(로그아웃 · 계정 복구 안내, #385)가 떠 있는 시간
        case toast
        // 앱을 쓰는 중 도착한 알림 구독(#394). AppTab 생명주기 동안만 유지한다.
        case notificationArrivalObserver
    }

    // 세 번째 탭은 설정 대신 대회(#240). 설정은 MY 오른쪽 위로 옮겼다(#241).
    public enum Tab: String, CaseIterable, Equatable, Sendable {
        case home = "홈"
        case competition = "대회"
        case myPage = "MY"
    }

    @ObservableState
    public struct State: Equatable {
        var selectedTab: Tab = .home
        // 화면에 띄워 둔 탭. 앱을 켤 때 안 보이는 탭(대회 웹·MY)까지 한꺼번에 띄우면 그 요청이 홈 피드와 같은 순간에
        // 서버로 몰리므로, 홈 피드가 보인 뒤나 그 탭에 처음 들어갈 때 띄운다(#271). 한 번 띄운 탭은 내리지 않는다.
        var mountedTabs: Set<Tab> = [.home]
        // 홈 위에 인사 장면이 떠 있는지. 떠 있는 동안은 안 보이는 탭을 띄우지 않는다 —
        // 웹뷰를 만드는 비용이 인사 움직임을 끊지 않게 한다(#207).
        var isGreetingShowing: Bool

        // 각 탭의 독립적인 State
        var home: CommunityFeature.State
        var competition: CompetitionTabFeature.State
        var myPage: MyProfileFeature.State

        // 로그인 모달
        @Presents var loginCover: LoginFeature.State?
        // 게스트가 로그인이 필요한 행위(커뮤니티 글쓰기·대회 관심 등)를 할 때 노출되는 공통 AppAlert 표시 여부
        var isLoginPromptPresented: Bool = false
        // 로그인 안내를 띄운 이유(#392). 알럿 제목이 이 값을 따르고, 모르는 이유 · 이유 없음은 nil(기본 문구).
        var loginPromptReason: AnalyticsEvent.LoginReason?
        // 갱신 토큰 만료로 게스트가 됐음을 알림(#373). 로그아웃 · 탈퇴에는 띄우지 않는다.
        var isSessionExpiredAlertPresented = false
        // 쓰던 중 영구 정지돼 게스트가 됐음을 알리는 차단 안내(#563). 만료 안내 대신 띄운다.
        var banAlert: AccountSanction?
        var isOpeningBanMail = false
        // 탈퇴를 마쳤다는 안내(#385). 30일 유예와 다시 로그인하면 취소된다는 걸 알려, 무심코 로그인해 되살리지 않게 한다.
        var isWithdrawalNoticePresented = false
        // 탈퇴 안내가 말할 삭제일(#563). 설정의 탈퇴 확인 화면에 보인 날짜와 같다.
        var withdrawalDeletionDate: Date?
        // 탭 화면 아래 토스트(로그아웃 · 계정 복구 안내, #385)
        var toast: ToastState?
        // 관심 대회 알림을 켰는데 기기 알림이 꺼져 있을 때 설정 앱으로 안내하는 AppAlert 표시 여부(#257)
        var isDeviceNotificationAlertPresented: Bool = false
        // 그 안내를 띄운 곳(#564) — 본문이 따른다. 닫혀 가는 동안 문구가 바뀌지 않게 닫아도 두고, 다음에 띄울 때 덮는다.
        var deviceNotificationAlertTopic: DeviceAlertTopic = .competition
        // 웹의 관심 대회 알림에서 꺼짐 안내를 띄웠는지(#395). 웹은 관심 등록마다 알려 와서, 여러 개 누를 때마다 뜨지 않게 한다.
        // 로그인하면 이 State가 새로 만들어져 다시 한 번 띄운다.
        var didShowWebDeviceNotificationAlert = false
        // 첫 글 · 댓글을 올린 뒤 알림 권한을 묻기 전 한 줄 안내(#333) 표시 여부
        var isNotificationPromptPresented: Bool = false
        // 그 안내를 띄운 이유(#543) — 문구와 분석 trigger가 따른다. 닫혀 가는 동안 문구가 바뀌지 않게 닫아도 두고, 다음에 띄울 때 덮는다.
        var notificationPromptReason: NotificationPromptReason = .contentCreated
        // 그 안내에서 [알림 받기]를 누름. 권한 창에 답하기 전엔 기기 알림이 아직 '안 물음'이라, 그사이 온 신호로 안내를 다시 띄우지 않게 한다.
        // 누른 뒤엔 허용 · 거절 어느 쪽이든 다시 물을 일이 없다. 다른 계정으로 바뀌면 다시 묻게 로그아웃 때 되돌린다.
        var didTapNotificationPromptAllow = false
        // 로그인 모달이 어느 탭 웹뷰의 행위(글쓰기·관심 등록 등)에서 트리거됐는지(홈·대회).
        // 값이 있으면 로그인 성공 시 탭 전환 없이 그 탭에 머물러 행위를 복귀시키고,
        // 취소 시 그 웹에 AUTH_LOGIN_CANCELLED를 보내 대기 중 행위를 폐기시킨다.
        var pendingWebLoginTab: Tab?
        // 비로그인으로 누른 대회 상세의 '내 기록에 남기기'(#250). 로그인하면 이 대회로 기록 추가를 상세를 연 그 탭에 이어서 연다(#304).
        var pendingCompetitionRecord: PendingCompetitionRecord?
        // 세션 이벤트 구독을 onAppear 중복 호출에도 한 번만 시작하기 위한 가드.
        var didStartSessionObserver: Bool = false
        // 웹뷰 위임 토큰 갱신이 진행 중인지. 리스트·상세 여러 웹뷰가 동시에 만료를 감지해도
        // 갱신은 한 번만 태우고 결과를 모두에게 전파한다. (refreshToken은 서버에서 1회용으로 회전)
        var isRefreshingWebToken: Bool = false
        // 로그아웃 정리(서버 요청·FCM 폐기)가 끝나 게스트로 바뀌기 전까지 다시 들어온 로그아웃을 막는다.
        var isLoggingOut: Bool = false
        // 테스트용 서버 전환으로 시작한 로그아웃이면 끝날 때 재시작 안내를 함께 띄운다(#551).
        var isServerChangeLogout = false

        var authInfo: AuthInfo

        public init(authInfo: AuthInfo, isGreetingShowing: Bool = false) {
            self.authInfo = authInfo
            self.isGreetingShowing = isGreetingShowing
            // 이미 로그인 상태로 진입하면 WEBVIEW_READY 핸드셰이크 때 토큰을 주입하도록 전달.
            let home = CommunityFeature.State(accessToken: authInfo.accessToken)
            self.home = home
            // 대회 웹은 커뮤니티 웹과 같은 origin(테스트용 도메인 오버라이드 포함)으로 연다.
            self.competition = CompetitionTabFeature.State(base: home.url, accessToken: authInfo.accessToken)
            self.myPage = MyProfileFeature.State(authInfo: authInfo)
        }
    }

    public enum Action: Sendable {
        case view(ViewAction)
        case `internal`(InternalAction)

        // 자식 Feature 액션 연결
        case home(CommunityFeature.Action)
        case competition(CompetitionTabFeature.Action)
        case myPage(MyProfileFeature.Action)

        case loginCover(PresentationAction<LoginFeature.Action>)

        // 부모(AppFeature)가 파싱해 넘긴 유니버설 링크.
        case deepLink(DeepLink)
        // 부모(AppFeature)가 홈을 덮던 인사 장면을 걷었다(끝남·건너뜀·딥링크로 접힘).
        case greetingFinished
        // 부모(AppFeature)의 첫 화면 로그인이 탈퇴 유예 중인 계정을 되살렸다(#385).
        case accountRestored

        @CasePathable
        public enum ViewAction: Sendable {
            case onAppear
            case sceneBecameActive
            case tabSelected(Tab)
            // 탭 바 칸 · 맨 위로를 사람이 누름(#432). 코드도 tabSelected를 보내고, 맨 위로와 탭 다시 누름은 같은
            // tabReselected라 누름 기록이 둘을 구분하도록 따로 받아 기존 액션으로 넘긴다.
            case tabBarItemTapped(Tab)
            case scrollToTopTapped
            case loginPromptLoginTapped
            case loginPromptDismissed
            // 로그인 안내 알럿의 [취소] 버튼 전용. (loginPromptDismissed는 알럿이 닫힐 때마다
            // 바인딩에 의해 함께 호출되므로, 취소 부수효과는 이 액션에만 둔다.)
            case loginPromptCancelTapped
            // 기기 알림 꺼짐 안내(#257)의 [설정으로 가기]·닫힘([나중에] 포함)
            case deviceNotificationAlertSettingsTapped
            case deviceNotificationAlertDismissed
            // 알림 권한 안내(#333)의 [알림 받기] · [나중에] · 내려 닫기
            case notificationPrompt(NotificationPromptAction)
            case sessionExpiredAlert(SessionExpiredAlertAction)
            // 영구 정지 차단 안내(#563)의 [메일 보내기] · [확인]
            case banAlert(BanAlertAction)
            // 탈퇴 안내(#385)의 [확인] · 닫힘
            case withdrawalNoticeDismissed
            case toastSwiped
        }

        public enum InternalAction: Sendable {
            case showLoginPromptAlert(reason: AnalyticsEvent.LoginReason?)
            case showLoginModal
            case showDeviceNotificationAlert
            // 관심 대회 알림 켜기(#257) · 알림 권한 안내(#333) 중 권한 창에서 허용함. 그 사이 로그아웃했을 수 있어 지금 상태를 보고 FCM을 등록한다.
            case notificationPermissionGranted
            // 알림 권한 안내(#333) · 설정의 관심 대회 알림 켜기로 띄운 시스템 권한 창에 답함(#426).
            // 루트의 분석 기록만 본다 — 동작은 notificationPermissionGranted · showDeviceNotificationAlert가 맡는다.
            case notificationPromptPermissionAnswered(granted: Bool, reason: NotificationPromptReason)
            case competitionSettingPermissionAnswered(granted: Bool)
            // 알림 권한 안내(#333)를 띄울 때가 됨 — 그사이 다른 알럿 · 덮개가 떴으면 건너뛴다.
            case presentNotificationPrompt(NotificationPromptReason)
            // 앱이 켜져 있는 동안 FCM 토큰이 바뀜(#332).
            case fcmTokenRefreshed(String)
            // 앱을 쓰는 중 알림이 도착함(#394).
            case notificationArrived
            // 웹 주도 로그아웃 요청(AUTH_LOGOUT_REQUEST) 처리.
            case performWebLogout
            case webLogoutCompleted
            // 탈퇴 뒤 로컬 세션 정리(signOut · 쿠키 · FCM 폐기)가 끝남(#385).
            case withdrawalCleanupFinished
            case showToast(ToastState)
            case toastDismissed
            // 401 인터셉터가 방송한 세션 이벤트 수신.
            case sessionEvent(AuthSessionEvent)
            // 웹뷰 위임 토큰 갱신 성공 → 새 토큰을 웹에 주입.
            case tokenRefreshSucceeded(accessToken: String)
            // 웹뷰 위임 토큰 갱신이 네트워크·서버 오류로 일시 실패 → 세션은 유지한다.
            case tokenRefreshFailed
            // 토큰 갱신 불가(세션 만료) → 게스트로 전환 + 웹 세션 정리.
            case handleSessionExpired
            // 토큰 갱신이 영구 정지로 거절됨(#563) → 세션 만료와 같이 정리하고 차단 안내.
            case handleAccountBanned(AccountSanction)
            case banMailOpenFinished(opened: Bool)
            // 대회 상세에서 연 기록 추가의 저장 결과(#250, #304). id·stack은 결과를 돌려줄 입력 화면과 그 화면이 쌓인 스택.
            // webCompetitionId는 웹이 기록 추가를 열 때 보낸 대회 id — 성공하면 열린 웹에 알린다(#397).
            case competitionRecordSaved(
                id: StackElementID,
                stack: CompetitionRecordStack,
                webCompetitionId: Int?,
                competition: Competition,
                TaskResult<CommunityProfile>
            )
        }
    }

    // MARK: - Dependencies
    @Dependency(\.firebaseClient) var firebaseClient
    @Dependency(\.userClient) var userClient
    @Dependency(\.authClient) var authClient
    @Dependency(\.authSessionEventClient) var authSessionEventClient
    @Dependency(\.notificationPermissionClient) var notificationPermissionClient
    @Dependency(\.communityClient) var communityClient
    @Dependency(\.openURL) var openURL
    @Dependency(\.pushNotificationClient) var pushNotificationClient
    @Dependency(\.continuousClock) var clock
    @Dependency(\.analyticsClient) var analyticsClient
    @Dependency(\.guestBrowseClient) var guestBrowseClient

    public var body: some ReducerOf<Self> {
        Scope(state: \.home, action: \.home) {
            CommunityFeature()
        }
        Scope(state: \.competition, action: \.competition) {
            CompetitionTabFeature()
        }
        Scope(state: \.myPage, action: \.myPage) {
            MyProfileFeature()
        }

        Reduce { state, action in
            switch action {
            case .view(.onAppear):
                // 401 인터셉터의 세션 이벤트(토큰 자동 갱신/세션 만료)와 FCM 토큰 교체를 구독한다.
                guard !state.didStartSessionObserver else { return .none }
                state.didStartSessionObserver = true
                return .merge(
                    .run { send in
                        for await event in authSessionEventClient.events() {
                            await send(.internal(.sessionEvent(event)))
                        }
                    }
                    .cancellable(id: CancelID.sessionObserver, cancelInFlight: false),
                    .run { send in
                        for await token in firebaseClient.tokenRefreshes() {
                            await send(.internal(.fcmTokenRefreshed(token)))
                        }
                    }
                    .cancellable(id: CancelID.tokenRefreshObserver, cancelInFlight: false),
                    observeNotificationArrivals()
                )

            case .internal(.notificationArrived):
                return Self.refreshUnreadOnArrival(state)

            case let .view(.tabBarItemTapped(tab)):
                return .send(.view(.tabSelected(tab)))

            case .view(.scrollToTopTapped):
                return Self.scrollToTop(state)

            case let .view(.tabSelected(tab)):
                return Self.selectTab(tab, into: &state)

            case .view(.sceneBecameActive):
                guard !state.authInfo.isGuest else { return .none }
                // MY 탭을 보고 있을 때만 포그라운드 복귀 재조회 (#69)
                let refreshMyPage: Effect<Action> = state.selectedTab == .myPage
                    ? .send(.myPage(.view(.sceneBecameActive)))
                    : .none
                // 로그아웃 중이면 폐기할 토큰을 다시 등록하게 된다
                return .merge(refreshMyPage, state.isLoggingOut ? .none : resyncDeviceTokenIfPermitted())

            // MARK: - 설정 (MY 스택에서 연다, #241)

            case .myPage(.delegate(.settings(.loginRequested))),
                 .myPage(.delegate(.loginRequested)):
                return .send(.internal(.showLoginModal))

            case let .myPage(.delegate(.settings(.didWithdrawSuccessfully(deletionDate)))):
                return finishWithdrawal(&state, deletionDate: deletionDate)

            case .internal(.withdrawalCleanupFinished), .view(.withdrawalNoticeDismissed), .accountRestored,
                 .internal(.showToast), .internal(.toastDismissed), .view(.toastSwiped):
                return reduceAccountNotice(action, into: &state)

            // MARK: - Community Web Bridge Delegate
            case let .home(.delegate(.loginPromptRequested(reason))):
                // 커뮤니티 웹뷰의 비로그인 행위 → "로그인이 필요해요" 안내 알럿(소프트 유도).
                state.pendingWebLoginTab = .home
                Log.trace("커뮤니티 로그인 알럿 요청: reason=\(reason ?? "-")", category: .view, level: .info)
                return .send(.internal(.showLoginPromptAlert(reason: Self.loginReason(from: reason))))

            case let .home(.delegate(.loginModalRequested(reason))):
                // 커뮤니티 웹뷰의 비로그인 행위 → 로그인 모달 즉시 노출(다이렉트).
                state.pendingWebLoginTab = .home
                Log.trace("커뮤니티 로그인 모달 요청: reason=\(reason ?? "-")", category: .view, level: .info)
                return .send(.internal(.showLoginModal))

            // 커뮤니티 피드·글 상세·댓글에서 내 이름 탭(#116).
            // 남의 사진을 누를 때처럼 MY 화면을 커뮤니티 스택에 쌓아 뒤로가기로 돌아오게 한다(#197).
            // 탭의 MY가 불러 둔 프로필을 넘겨 바로 그린다. 게스트는 커뮤니티 행위와 같이 로그인 안내를 띄운다.
            case .home(.delegate(.myProfileRequested)):
                guard !state.authInfo.isGuest else {
                    // 웹이 보낸 이유가 아니라 기본 문구를 쓴다 — 게스트에게 "프로필을 볼 수 있어요"는 어색하다(#392).
                    return .send(.internal(.showLoginPromptAlert(reason: nil)))
                }
                CommunityFeature.pushMyProfile(.pushed(from: state.myPage), into: &state.home)
                return .none

            // MY 탭 웹 서브뷰(커뮤니티 활동·차단한 회원)·대회 탭 웹에서 내 이름 탭. 탭바에서 MY를 누른 것과 같은 경로라 프로필 재조회도 그대로 따른다.
            // 내 이름은 내 프로필을 뜻하므로, MY에 열어 둔 하위 화면(커뮤니티 활동 등)은 닫고 프로필 첫 화면으로 보낸다.
            case .myPage(.delegate(.webSubview(.myTabRequested))),
                 .competition(.delegate(.myTabRequested)):
                if !state.authInfo.isGuest {
                    state.myPage.path.removeAll()
                    state.home.detailCover = nil
                    state.home.coverPath.removeAll()
                }
                return .send(.view(.tabSelected(.myPage)))

            // 설정의 로그아웃 확인(#241)도 같은 경로 — 설정은 MY 스택의 한 화면이라 닫히면 거기서 돌던 요청이 취소된다.
            case .home(.delegate(.logoutRequested)),
                 .myPage(.delegate(.webSubview(.logoutRequested))),
                 .myPage(.delegate(.settings(.logoutConfirmed))),
                 .competition(.delegate(.webSubview(.logoutRequested))):
                return .send(.internal(.performWebLogout))

            case .home(.delegate(.tokenRefreshRequested)),
                 .myPage(.delegate(.webSubview(.tokenRefreshRequested))),
                 .competition(.delegate(.webSubview(.tokenRefreshRequested))):
                // 하이브리드 토큰 소유권은 네이티브 — 웹뷰 만료 시 네이티브 refresh로 갱신해 웹에 돌려준다.
                // 갱신 결과는 열려 있는 모든 웹뷰에 전파되므로, 진행 중이면 그 응답을 함께 기다리면 된다.
                // 로그아웃 중엔 이전 계정 토큰을 새로 받지 않는다 — 웹은 곧 AUTH_LOGOUT을 받는다(#372).
                guard !state.isRefreshingWebToken, !state.isLoggingOut else { return .none }
                state.isRefreshingWebToken = true
                return .run { send in
                    do {
                        let accessToken = try await authClient.refreshSession()
                        await send(.internal(.tokenRefreshSucceeded(accessToken: accessToken)))
                    } catch DomainError.apiError(code: .invalidRefreshToken, message: _) {
                        // refresh 토큰까지 무효일 때만 세션을 끝낸다(네트워크 레이어가 세션 만료를 이 코드로 매핑).
                        Log.trace("웹뷰 위임 토큰 갱신 실패 → 세션 만료 처리", category: .network, level: .error)
                        await send(.internal(.handleSessionExpired))
                    } catch let DomainError.accountBanned(sanction) {
                        // 영구 정지(#563) — 웹 위임 갱신은 방송하지 않으므로 여기서 차단 처리로 보낸다.
                        Log.trace("웹뷰 위임 토큰 갱신이 영구 정지로 거절 → 차단 처리", category: .network, level: .error)
                        await send(.internal(.handleAccountBanned(sanction)))
                    } catch {
                        Log.trace("웹뷰 위임 토큰 갱신 일시 실패 → 세션 유지: \(error)", category: .network, level: .error)
                        await send(.internal(.tokenRefreshFailed))
                    }
                }
                .cancellable(id: CancelID.webTokenRefresh, cancelInFlight: true)

            // MARK: - MY 탭 웹 서브뷰 (#44)

            // '커뮤니티 활동'을 MY 탭 스택에 push한다. 커뮤니티 웹뷰와 같은 origin(테스트용 도메인 오버라이드 포함)과
            // 최신 토큰을 써서, 세션 쿠키를 가진 웹뷰에 다른 origin이 실리거나 옛 토큰이 주입되지 않게 한다.
            case .myPage(.delegate(.communityActivityRequested)):
                guard
                    let base = state.home.url,
                    let url = CommunityFeature.myActivityURL(base: base)
                else { return .none }
                state.myPage.path.append(.communityDetail(Self.myTabActivity(url: url, accessToken: state.home.accessToken)))
                return .none

            // MY(탭이든 커뮤니티에 쌓인 것이든)에서 프로필을 저장하면 열린 웹뷰 모두가 내 프로필을 다시 불러오게 한다(jiu-jitsu-frontend#413).
            case .myPage(.delegate(.profileUpdated)):
                return Self.broadcastProfileUpdated()
            // 홈 · 대회 탭에 쌓인 MY나 남의 프로필 띠 묻기에서 저장함 → 웹에 알리고, 탭 MY도 다시 불러온다.
            // 탭 MY는 프로필이 있으면 다시 나타나도 부르지 않아, 그대로 두면 다른 탭에 갔다 와야 바뀌었다(QA A2-3).
            // MY(탭이든 홈에 쌓인 것이든)에서 등록 대회에 이어 붙인 기록을 저장함 → 웹 경로 저장처럼 그 대회의 배너 · 카드를 닫게 알린다(QA A3-4).
            case let .myPage(.delegate(.competitionRecordAdded(competitionId))),
                 let .home(.delegate(.competitionRecordAdded(competitionId))):
                return Self.broadcastCompetitionRecordSaved(webCompetitionId: competitionId)
            case .home(.delegate(.profileUpdated)), .competition(.delegate(.profileUpdated)):
                return .merge(
                    Self.broadcastProfileUpdated(),
                    .send(.myPage(.internal(.profileChangedElsewhere)))
                )
            // 어느 탭에서 연 남의 프로필이든 차단·해제하면 열린 웹뷰 모두가 그 회원 글·댓글을 다시 불러오게 한다(#328).
            case let .home(.delegate(.userBlockChanged(userId, blocked))),
                 let .competition(.delegate(.userBlockChanged(userId, blocked))),
                 let .myPage(.delegate(.userBlockChanged(userId, blocked))):
                return .merge(
                    .send(.home(.session(.userBlockChanged(userId: userId, blocked: blocked)))),
                    .send(.competition(.session(.userBlockChanged(userId: userId, blocked: blocked)))),
                    .send(.myPage(.session(.userBlockChanged(userId: userId, blocked: blocked))))
                )

            // MY 탭 웹 서브뷰는 로그인한 사람만 여는 화면(커뮤니티 활동·차단한 회원)이라 웹의 대기 중 행위를 되살릴 일이 없어
            // 웹발 로그인(pendingWebLoginTab)으로 표시하지 않는다.
            case let .myPage(.delegate(.webSubview(.loginPromptRequested(reason)))):
                return .send(.internal(.showLoginPromptAlert(reason: Self.loginReason(from: reason))))

            case .myPage(.delegate(.webSubview(.loginModalRequested))):
                return .send(.internal(.showLoginModal))

            // '차단한 회원'(#56)을 MY 스택(설정 위)에 push한다. '커뮤니티 활동'과 같은 이유로 리스트 웹뷰의 origin·최신 토큰을 쓴다.
            case .myPage(.delegate(.settings(.blockedUsersRequested))):
                guard
                    let base = state.home.url,
                    let url = CommunityFeature.blockedUsersURL(base: base)
                else { return .none }
                state.myPage.path.append(.communityDetail(.init(url: url, accessToken: state.home.accessToken)))
                return .none

            // MARK: - 대회 탭 웹 (#240)

            // 비로그인 관심 등록 등 → 커뮤니티와 같이 로그인 안내. 로그인하면 대회 탭에 머물러 웹이 하던 행위로 돌아간다.
            case let .competition(.delegate(.webSubview(.loginPromptRequested(reason)))):
                state.pendingWebLoginTab = .competition
                return .send(.internal(.showLoginPromptAlert(reason: Self.loginReason(from: reason))))

            case .competition(.delegate(.webSubview(.loginModalRequested))):
                state.pendingWebLoginTab = .competition
                return .send(.internal(.showLoginModal))

            // 글 · 댓글을 올림(#333) · 밸런스 게임에 투표함(#543). 어느 탭의 웹이든 한곳에서 받아, 아직 알림 권한을 묻지 않았으면 한 줄 안내 뒤 묻는다.
            case let .home(.delegate(.contentCreated(kind))), let .competition(.delegate(.webSubview(.contentCreated(kind)))),
                 let .myPage(.delegate(.webSubview(.contentCreated(kind)))):
                return promptNotificationPermissionIfNeeded(state, reason: NotificationPromptReason(kind))

            // 관심 대회 '알림 받기' · 상세 종(#257 · #395), 글 · 밸런스 게임 종(#466). 웹은 홈 피드(글 속 대회 카드)·글 상세·알림함·대회 화면 어디서든 보내므로
            // 모든 탭의 웹을 한곳에서 받는다. 기기 알림은 메시지를 받은 웹 화면이 보고 답했다.
            // 설정 값은 웹이 서버에 저장했으니(#281) 열려 있는 설정 › 알림만 다시 읽힌다.
            case let .competition(.delegate(.deviceAlertsChecked(check, topic))),
                 let .home(.delegate(.deviceAlertsChecked(check, topic))),
                 let .myPage(.delegate(.webSubview(.deviceAlertsChecked(check, topic)))):
                let refresh = Self.refreshOpenNotificationSetting(state)
                return .merge(Self.handleWebDeviceAlertsCheck(check, topic: topic, into: &state), refresh)

            // 설정 › 알림에서 '관심 대회 알림'을 켬(#257). 웹의 '알림 받기'와 같이 기기 알림 상태를 보고 안내한다.
            // 직접 켠 동작이라 꺼짐 안내는 실행당 한 번으로 줄이지 않는다.
            // 안내 알럿은 이 화면의 최상위 덮개라 MY 스택에 쌓인 설정 화면 위에도 그려진다.
            case .myPage(.delegate(.settings(.competitionAlertTurnedOn))):
                return enableCompetitionAlerts()

            // 대회 탭에서 연 알림함을 닫음(#258) → 홈의 새 알림 점을 다시 조회한다. 대회 탭의 종도 같은 값을 그린다.
            case .competition(.delegate(.unreadNotificationRefreshRequested)):
                return .send(.home(.unreadNotificationRefreshRequested))

            // 웹의 '피드로 가기'(OPEN_HOME_FEED) — 연 탭마다 무엇을 닫는지는 AppTabFeature+HomeFeed.
            case let .competition(.delegate(.homeFeedRequested(filter))):
                return Self.showHomeFeed(from: .competition, filter: filter, into: &state)

            case let .home(.delegate(.homeFeedRequested(filter))):
                return Self.showHomeFeed(from: .home, filter: filter, into: &state)

            case let .myPage(.delegate(.webSubview(.homeFeedRequested(filter)))):
                return Self.showHomeFeed(from: .myPage, filter: filter, into: &state)

            // 끝난 대회의 '내 기록에 남기기'(#250). 웹은 비로그인이면 로그인 안내를 대신 보내지만, 웹과 앱의 로그인 상태가
            // 어긋났을 때를 대비해 앱도 막는다 — 로그인 모달을 띄우고, 로그인하면 이 대회로 이어서 연다.
            // 홈에서 연 대회 상세도 같이 처리하고(#304), 기록 추가는 상세를 연 그 탭 스택에 쌓는다 — 탭은 바꾸지 않는다.
            case let .competition(.delegate(.competitionRecordRequested(payload))):
                return Self.requestCompetitionRecord(payload, from: .competition, into: &state)

            case let .home(.delegate(.competitionRecordRequested(payload))):
                return Self.requestCompetitionRecord(payload, from: .home, into: &state)

            // MY 탭의 커뮤니티 활동 → 글 → 대회 상세(QA A3-9)
            case let .myPage(.delegate(.webSubview(.competitionRecordRequested(payload)))):
                return Self.requestCompetitionRecord(payload, from: .myPage, into: &state)

            // 기록 추가 저장(#250). 대회 탭·홈 스택·홈 모달 안 스택 어디에 쌓였든 같은 저장을 거친다(#304).
            case let .competition(.path(.element(id: id, action: .competitionInfo(.delegate(.didFinishAdding(competition)))))):
                return saveCompetitionRecord(competition, id: id, stack: .competition, state: state)

            case let .home(.path(.element(id: id, action: .competitionInfo(.delegate(.didFinishAdding(competition)))))):
                return saveCompetitionRecord(competition, id: id, stack: .home, state: state)

            case let .home(.coverPath(.element(id: id, action: .competitionInfo(.delegate(.didFinishAdding(competition)))))):
                return saveCompetitionRecord(competition, id: id, stack: .homeCover, state: state)

            case let .myPage(.path(.element(id: id, action: .competitionInfo(.delegate(.didFinishAdding(competition)))))):
                return saveCompetitionRecord(competition, id: id, stack: .myPage, state: state)

            // MARK: - DeepLink

            case let .deepLink(.competitionDetail(url, _)):
                // 대회 상세는 대회 탭 스택에 연다. 홈 상세 모달이 떠 있으면 탭을 바꿔도 가려지므로 닫는다.
                // 탭 전환이 대회 웹을 다시 만들 수 있어(주소 미정이었던 경우) 전환을 마친 뒤 상세를 쌓는다.
                state.home.detailCover = nil
                state.home.coverPath.removeAll()
                // 토큰은 갱신이 반영된 커뮤니티 쪽 값을 먼저 쓴다(대회 탭을 다시 만들 때와 같은 순서).
                let accessToken = state.home.accessToken ?? state.competition.web?.accessToken ?? state.authInfo.accessToken
                return .concatenate(
                    state.selectedTab == .competition ? .none : .send(.view(.tabSelected(.competition))),
                    .send(.competition(.openDetail(url: url, accessToken: accessToken)))
                )

            case .deepLink(.competitionList):
                // 대회 목록은 대회 탭의 루트다(#583). 상세 링크와 같이 홈 상세 모달을 닫고 탭을 바꾼 뒤, 쌓인 화면을 닫는다.
                state.home.detailCover = nil
                state.home.coverPath.removeAll()
                return .concatenate(
                    state.selectedTab == .competition ? .none : .send(.view(.tabSelected(.competition))),
                    .send(.competition(.showList))
                )

            case let .deepLink(link):
                // 대회 외의 딥링크 대상은 모두 커뮤니티 영역이라, 다른 탭에 있었다면 홈으로 되돌린 뒤 넘긴다.
                // 탭바로 돌아올 때처럼 새 알림 점도 다시 조회한다(탭 뷰가 유지돼 onAppear가 다시 오지 않음).
                let isEnteringHome = state.selectedTab != .home
                state.selectedTab = .home
                state.myPage.isWaitingBeltEntrance = false
                return .merge(
                    isEnteringHome ? .send(.home(.view(.tabEntered))) : .none,
                    .send(.home(.deepLink(link)))
                )

            // 테스트용 서버 전환: 저장된 토큰은 지금 서버 것이라 새 서버로 넘어가기 전에 로그아웃한다(#551).
            // 로그아웃 중이면 그 흐름이 끝날 때 안내만 바꾼다.
            case let .home(.delegate(.debugServerChangeRequested(server))):
                guard !state.authInfo.isGuest else {
                    return .send(.internal(.showToast(ToastState(message: Self.restartNotice(for: server), status: .info))))
                }
                state.isServerChangeLogout = true
                return .send(.internal(.performWebLogout))

            // 홈 웹 origin이 바뀌면(테스트용 IP 적용 · 해제) 대회 탭 웹도 같은 origin으로 다시 만든다.
            // 그대로 두면 옛 origin에 남은 대회 탭은 앱 웹 호스트에서 빠져 브리지 메시지가 모두 버려진다.
            case .home(.delegate(.debugWebOriginChanged)):
                state.competition = CompetitionTabFeature.State(
                    base: state.home.url,
                    accessToken: state.home.accessToken ?? state.authInfo.accessToken
                )
                return .none

            // 테스트용 '딥링크로 열기'도 실제 링크와 같은 라우팅을 거친다.
            case let .home(.delegate(.debugDeepLinkRequested(link))):
                return .send(.deepLink(link))

            case .greetingFinished:
                state.isGreetingShowing = false
                return .none

            case .home, .competition, .myPage:
                return .none
                
            // MARK: - Login Logic
            case let .internal(.showLoginPromptAlert(reason)):
                // 만료 안내가 이미 [로그인]을 묻고 있으면 겹쳐 띄우지 않는다. 웹의 대기 행위는 그 알럿의 결과를 따른다(#373).
                guard !state.isSessionExpiredAlertPresented else { return .none }
                state.loginPromptReason = reason
                state.isLoginPromptPresented = true
                return .none

            case .internal(.showLoginModal):
                state.loginCover = LoginFeature.State()
                return .none

            case .internal(.showDeviceNotificationAlert):
                state.deviceNotificationAlertTopic = .competition
                state.isDeviceNotificationAlertPresented = true
                return .none

            case .internal(.notificationPermissionGranted):
                // 방금 허용했으면 푸시 등록·FCM 토큰 발급·서버 등록을 앱 진입 동기화와 같은 흐름으로 잇는다.
                // 비로그인은 서버에 기기를 등록할 수 없어 권한만 받아 두고, 로그인 때 FCM 동기화가 등록한다.
                // 권한 창이 떠 있는 동안 웹이 관심 대회 알림을 연달아 보내면 허용이 여러 번 올 수 있어 등록은 하나만 돌린다(#395).
                guard !state.authInfo.isGuest else { return .none }
                return .run { _ in
                    await FCMAppInfoSync.syncOnAppLaunch(firebaseClient: firebaseClient, userClient: userClient)
                }
                .cancellable(id: CancelID.deviceTokenSync, cancelInFlight: true)

            case let .internal(.fcmTokenRefreshed(token)):
                // 서버에는 옛 토큰이 남아 다음 콜드 스타트까지 푸시가 가지 않는다. 비로그인은 등록할 계정이 없다.
                guard !state.authInfo.isGuest, !state.isLoggingOut else { return .none }
                return registerRefreshedFCMToken(token)

            case .view(.deviceNotificationAlertSettingsTapped):
                state.isDeviceNotificationAlertPresented = false
                return .run { _ in
                    // 앱 설정 첫 화면이 아니라 이 앱의 알림 설정으로 바로 간다(iOS 16+).
                    guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
                    await openURL(url)
                }

            case .view(.deviceNotificationAlertDismissed):
                state.isDeviceNotificationAlertPresented = false
                return .none

            case let .internal(.presentNotificationPrompt(reason)):
                return Self.presentNotificationPrompt(reason, into: &state)

            case let .view(.notificationPrompt(action)):
                return reduceNotificationPrompt(action, into: &state)

            case let .view(.sessionExpiredAlert(action)):
                return Self.reduceSessionExpiredAlert(action, into: &state)

            case .internal(.performWebLogout):
                guard !state.isLoggingOut else { return .none }
                state.isLoggingOut = true
                // 서버 세션 정리 실패는 로컬 로그아웃을 막지 않는다(토큰은 signOut으로 정리).
                // 게스트 전환(webLogoutCompleted)은 FCM 토큰 폐기까지 끝낸 뒤에 한다. 먼저 전환하면
                // 그 사이 새 로그인이 폐기 직전의 토큰을 새 계정에 등록할 수 있다(#269).
                // 폐기와 겹친 기기 토큰 등록은 이전 계정에 새 토큰을 남기므로 먼저 끊는다(#332).
                // 끊긴 갱신은 응답이 오지 않으므로 진행 표시도 여기서 푼다.
                state.isRefreshingWebToken = false
                return .merge(
                    .cancel(id: CancelID.deviceTokenSync),
                    .cancel(id: CancelID.webTokenRefresh),
                    .run { [clock] send in
                        // 서버가 이 기기의 토큰 연결을 지우도록 함께 보낸다.
                        let fcmToken = firebaseClient.loadCachedToken().flatMap { $0.isEmpty ? nil : $0 }
                        // 느리고 끊기는 망에서 기본 제한 시간(30초)을 다 기다리면 그동안 화면이 로그인 상태 그대로라
                        // 무반응으로 보이고, 그사이 앱을 끄면 로그아웃이 안 된 채 남는다(QA A1-06).
                        // 서버 결과와 상관없이 로그아웃하는 정책(#65)이라 서버 요청은 최대 5초만 기다린다.
                        await Self.runWithTimeout(.seconds(5), clock: clock) {
                            _ = try? await authClient.serverLogout(fcmToken)
                        }
                        await authClient.signOut()
                        await WebSessionCookie.clear()
                        // 서버 요청이 실패해(오프라인 등) 연결이 남아도 이전 계정 푸시가 오지 않게 기기 토큰도 폐기한다.
                        await Self.discardDeviceFCMToken(firebaseClient, context: "logout")
                        await send(.internal(.webLogoutCompleted))
                    }
                )

            case .internal(.webLogoutCompleted):
                state.isLoggingOut = false
                // 로그아웃을 기다리는 사이 재시작 대기를 취소했을 수 있어, 끝나는 시점의 선택으로 문구를 정한다.
                let pendingServer = ServerEnvironment.selected
                let logoutToast = state.isServerChangeLogout && pendingServer != ServerEnvironment.current
                    ? ToastState(message: "로그아웃했어요. \(Self.restartNotice(for: pendingServer))", status: .success)
                    : AccountNotice.loggedOutToast
                state.isServerChangeLogout = false
                Self.resetToGuest(&state)
                return .merge(
                    // 다음 실행엔 로그인 화면부터(#526).
                    .run { [guestBrowseClient] _ in guestBrowseClient.forget() },
                    // 로그아웃을 기다리는 동안 웹 상태는 이전 토큰을 들고 있어 다시 그려질 때 쿠키를 되살릴 수 있다.
                    // 웹 상태를 게스트로 바꾼 뒤 한 번 더 지운다(#372).
                    .concatenate(
                        Self.broadcastLoggedOut(),
                        .run { _ in await WebSessionCookie.clear() }
                    ),
                    .cancel(id: CancelID.notificationPermission),
                    .cancel(id: CancelID.webTokenRefresh),
                    // 정리를 모두 마친 뒤 알린다 — 홈으로 돌아온 것만으로는 로그아웃이 됐는지 알 수 없다(#385).
                    .send(.internal(.showToast(logoutToast)))
                )

            case let .internal(.sessionEvent(event)):
                // 게스트 상태에서 들어온 잔여 이벤트는 무시한다(로그아웃 직후 등).
                // 로그아웃 중이면 정리는 로그아웃이 끝낸다. 로그아웃의 토큰 갱신에 합류한 다른 요청이 실패해
                // 세션 만료를 방송해도, 직접 로그아웃한 사람에게 '만료' 알럿은 거짓 안내다(#561).
                guard !state.authInfo.isGuest, !state.isLoggingOut else { return .none }
                switch event {
                case let .tokenRefreshed(accessToken, _):
                    // 네이티브 API가 갱신한 토큰을 웹뷰에도 동기화.
                    return .merge(
                        .send(.home(.session(.loggedIn(accessToken: accessToken)))),
                        .send(.competition(.session(.loggedIn(accessToken: accessToken)))),
                        .send(.myPage(.session(.loggedIn(accessToken: accessToken))))
                    )
                case .sessionExpired:
                    return .send(.internal(.handleSessionExpired))
                case let .accountBanned(sanction):
                    return .send(.internal(.handleAccountBanned(sanction)))
                }

            case let .internal(.tokenRefreshSucceeded(accessToken)):
                state.isRefreshingWebToken = false
                // 취소와 엇갈려 로그아웃 뒤에 도착한 응답은 이전 계정 토큰이라 웹에 넘기지 않는다.
                guard !state.authInfo.isGuest else { return .none }
                // 갱신 "응답"이므로 `.loggedIn`(중복 제거되는 수동 동기화)이 아니라 `.tokenRefreshed`로 내린다.
                // 다른 요청이 이미 갱신을 마쳐 토큰 값이 그대로여도, 요청한 웹뷰는 응답을 받아야 한다.
                return .merge(
                    .send(.home(.session(.tokenRefreshed(accessToken: accessToken)))),
                    .send(.competition(.session(.tokenRefreshed(accessToken: accessToken)))),
                    .send(.myPage(.session(.tokenRefreshed(accessToken: accessToken))))
                )

            case .internal(.tokenRefreshFailed):
                // 웹에 보낼 "일시 실패" 메시지가 없어, 요청한 웹뷰는 자체 타임아웃으로 그 호출만 실패 처리한다.
                // 다음 만료 감지 때 다시 갱신할 수 있도록 진행 표시만 푼다.
                state.isRefreshingWebToken = false
                return .none

            case .internal(.handleSessionExpired):
                // 이미 게스트면(로그아웃 직후 웹이 늦게 갱신을 요청한 경우 등) 만료 안내를 띄우지 않는다 — 직접 로그아웃한 사람에게 '만료'는 거짓 안내다.
                let wasLoggedIn = !state.authInfo.isGuest
                let cleanup = endExpiredSession(&state)
                state.isSessionExpiredAlertPresented = wasLoggedIn
                return cleanup

            case let .internal(.handleAccountBanned(sanction)):
                // 정리는 세션 만료와 같다(서버가 이 계정의 토큰을 더는 받지 않음). 안내만 '만료' 대신 차단으로.
                let wasLoggedIn = !state.authInfo.isGuest
                let cleanup = endExpiredSession(&state)
                if wasLoggedIn {
                    state.isSessionExpiredAlertPresented = false
                    state.banAlert = sanction
                }
                return cleanup

            case let .view(.banAlert(action)):
                return reduceBanAlert(action, into: &state)

            case let .internal(.banMailOpenFinished(opened)):
                state.isOpeningBanMail = false
                guard !opened else { return .none }
                return .send(.internal(.showToast(SanctionNotice.mailAddressCopiedToast)))

            case let .internal(.competitionRecordSaved(id, stack, webCompetitionId, competition, .success(profile))):
                // MY의 대회 기록 목록에도 바로 보이게 MY가 가진 프로필을 바꾼다.
                // 저장 중 로그아웃·세션 만료로 게스트가 됐으면 이전 계정의 프로필을 다시 넣지 않고, 웹에도 알리지 않는다.
                guard !state.authInfo.isGuest else { return .none }
                state.myPage.communityProfile = profile
                return .merge(
                    Self.finishCompetitionRecordSave(.succeeded(competition), id: id, stack: stack, state: state),
                    Self.broadcastCompetitionRecordSaved(webCompetitionId: webCompetitionId)
                )

            case let .internal(.competitionRecordSaved(id, stack, _, _, .failure(error))):
                Log.trace("Failed to add competition from competition detail: \(error)", category: .network, level: .error)
                analyticsClient.logErrorShown(error)
                // 입력 화면이 실패를 안내하고 입력값을 지켜 다시 저장하게 한다(MY와 같은 처리).
                return Self.finishCompetitionRecordSave(.failed, id: id, stack: stack, state: state)

            case .view(.loginPromptLoginTapped):
                state.isLoginPromptPresented = false
                return .send(.internal(.showLoginModal))

            case .view(.loginPromptDismissed):
                state.isLoginPromptPresented = false
                return .none

            case .view(.loginPromptCancelTapped):
                state.isLoginPromptPresented = false
                // 웹발 로그인 알럿을 취소하면 그 웹의 대기 중 행위(pendingAction)를 폐기시킨다.
                return Self.cancelPendingWebLogin(&state)

            case let .loginCover(.presented(.delegate(delegateAction))):
                switch delegateAction {
                case let .didLogin(newAuthInfo), let .didSignup(newAuthInfo):
                    // 웹발 로그인(커뮤니티·대회)은 탭 전환 없이 그대로 두어 원래 행위로 복귀시킨다.
                    // 그 외에는 기존 회원 로그인이면 MY 탭, 신규 가입이면 항상 홈 탭으로 보낸다(#72).
                    let isSignup = if case .didSignup = delegateAction { true } else { false }
                    let cameFromWeb = state.pendingWebLoginTab != nil
                    state.pendingWebLoginTab = nil
                    let pendingCompetitionRecord = state.pendingCompetitionRecord
                    state.pendingCompetitionRecord = nil
                    state.authInfo = newAuthInfo
                    state.myPage.authInfo = newAuthInfo
                    state.loginCover = nil
                    // 비로그인 MY에서 열어 둔 설정 등은 닫고, 같은 MY를 로그인 상태로 보인다(#242).
                    // 웹발 로그인이어도 닫는다 — 비로그인으로 연 설정이 남으면 로그인했는데도 '로그인' 줄만 보인다.
                    state.myPage.path.removeAll()
                    if !cameFromWeb {
                        state.selectedTab = isSignup ? .home : .myPage
                    }
                    // 로그인한 세션의 첫 MY에서 띠 링이 다시 돈다(#320). 바로 MY로 왔으면 띠가 오는 대로 돈다.
                    state.myPage.hasPlayedBeltEntrance = false
                    state.myPage.isWaitingBeltEntrance = state.selectedTab == .myPage
                    // 비로그인으로 누른 '내 기록에 남기기'(#250)를 이어서 연다. 프로필은 아래 loadProfile로 아직 받는 중이라
                    // 띠·체급 기본값 없이 열고, 저장 때 프로필이 없으면 그때 받아 온다.
                    if let pendingCompetitionRecord {
                        Self.pushCompetitionRecord(pendingCompetitionRecord.payload, from: pendingCompetitionRecord.tab, into: &state)
                    }
                    // 웹 세션 동기화: 새 access token을 커뮤니티·대회 웹뷰에 주입(있을 때만).
                    let syncWeb: Effect<Action> = newAuthInfo.accessToken.map {
                        .merge(
                            .send(.home(.session(.loggedIn(accessToken: $0)))),
                            .send(.competition(.session(.loggedIn(accessToken: $0))))
                        )
                    } ?? .none
                    return .merge(
                        .send(.myPage(.internal(.loadProfile))),
                        syncWeb,
                        Self.noticeIfRestored(newAuthInfo),
                        // 로그인한 사람에게 둘러보기 기록이 남으면, 나중에 만료됐을 때 만료 안내 없이 게스트 홈이 열린다(#526).
                        .run { [guestBrowseClient] _ in guestBrowseClient.forget() },
                        .run { _ in
                            await FCMAppInfoSync.syncAfterLoginSuccess(
                                firebaseClient: self.firebaseClient,
                                userClient: self.userClient
                            )
                        }
                    )

                case .skipLogin, .signupAbandoned:
                    // 웹발 로그인을 취소하면(가입을 그만둔 것 포함, #368) 그 웹의 대기 중 행위(pendingAction)를 폐기시킨다.
                    state.loginCover = nil
                    return Self.cancelPendingWebLogin(&state)
                }

            case .loginCover, .view, .internal:
                return .none

            }
        }
        .ifLet(\.$loginCover, action: \.loginCover) {
            LoginFeature()
        }

        // 띄울 탭은 어떤 액션 뒤에든 다시 맞춘다. 고른 탭은 탭바·로그인 완료·딥링크 등 여러 곳에서 바뀌고,
        // 홈 피드 덮개는 홈 웹의 신호로 걷힌다.
        Reduce { state, _ in
            Self.mountTabsIfNeeded(&state)
            return .none
        }
    }

    /// 고른 탭은 바로 띄우고, 홈 피드 덮개가 걷히면 나머지 탭도 띄운다(#271).
    /// 불러오기가 실패해 덮개가 걷혀도 띄운다 — 홈이 할 일을 마쳤으니 다른 탭을 미룰 이유가 없다.
    /// 인사 장면 중에는 미뤘다가 끝나면 띄운다(#207).
    private static func mountTabsIfNeeded(_ state: inout State) {
        if !state.mountedTabs.contains(state.selectedTab) {
            state.mountedTabs.insert(state.selectedTab)
        }
        let allTabs = Set(Tab.allCases)
        guard state.mountedTabs != allTabs, !state.home.isLoading, !state.isGreetingShowing else { return }
        state.mountedTabs = allTabs
    }

    /// `operation`을 최대 `duration`만 기다린다. 시간이 지나면 작업을 취소하고 바로 돌아온다.
    /// TaskGroup은 취소한 자식이 끝날 때까지 기다려, 취소를 늦게 받는 await(토큰 재발급 대기 등)가 끼면
    /// 시간 초과가 걸리지 않는다(Splash `waitAtMost`, #367). 그래서 두 비구조적 Task 중 먼저 끝난 쪽만 넘긴다.
    static func runWithTimeout(
        _ duration: Duration,
        clock: any Clock<Duration>,
        _ operation: @escaping @Sendable () async -> Void
    ) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let isResumed = LockIsolated(false)
            let resumeOnce: @Sendable () -> Void = {
                let shouldResume = isResumed.withValue { resumed in
                    defer { resumed = true }
                    return !resumed
                }
                if shouldResume { continuation.resume() }
            }
            let work = Task {
                await operation()
                resumeOnce()
            }
            Task {
                try? await clock.sleep(for: duration)
                work.cancel()
                resumeOnce()
            }
        }
    }

    /// 내 프로필이 바뀜 → 열린 웹뷰 모두가 내 프로필을 다시 불러오게 한다(jiu-jitsu-frontend#413).
    private static func broadcastProfileUpdated() -> Effect<Action> {
        .merge(
            .send(.home(.session(.profileUpdated))),
            .send(.competition(.session(.profileUpdated))),
            .send(.myPage(.session(.profileUpdated)))
        )
    }

}

// MARK: - 기기 알림 권한 · FCM 토큰

extension AppTabFeature {
    /// 앱 복귀 때 기기 토큰을 서버에 다시 등록한다(#332). 첫 권한 창에서 거절한 뒤 iOS 설정에서 켜고 돌아오면
    /// 서버에 이 기기 토큰이 없고, 앱 진입 등록이 오프라인으로 실패했어도 마찬가지다. 서버는 같은 토큰이면 OS 버전만 고친다.
    /// 아직 묻지 않았으면 등록 과정이 권한 창을 띄우므로 허용일 때만 한다 — 권한은 알림이 필요한 때에 묻는다.
    private func resyncDeviceTokenIfPermitted() -> Effect<Action> {
        .run { _ in
            guard await notificationPermissionClient.status() == .granted else { return }
            await FCMAppInfoSync.syncOnAppLaunch(firebaseClient: firebaseClient, userClient: userClient)
        }
        .cancellable(id: CancelID.deviceTokenSync, cancelInFlight: true)
    }

    /// 앱이 켜져 있는 동안 바뀐 FCM 토큰을 서버에 등록한다(#332). 서버는 같은 기기의 옛 토큰 행을 지우고 새로 저장한다.
    private func registerRefreshedFCMToken(_ token: String) -> Effect<Action> {
        .run { _ in
            await FCMAppInfoSync.syncRefreshedToken(token, userClient: userClient)
        }
        .cancellable(id: CancelID.deviceTokenSync, cancelInFlight: true)
    }

    static func restartNotice(for server: ServerEnvironment.Server) -> String {
        "앱을 다시 켜면 \(server.debugTitle)로 연결돼요"
    }

    /// 로그아웃·탈퇴 — 이 기기로 이전 계정 푸시가 가지 않게 FCM 토큰을 폐기한다.
    /// 캐시를 남기면 다음 로그인(syncAfterLoginSuccess)이 폐기된 토큰을 서버에 다시 등록하므로 함께 지운다.
    /// 캐시는 폐기보다 먼저 지운다 — 세션 만료는 게스트 전환이 먼저라, 폐기 중 시작된 새 로그인이
    /// 캐시의 옛 토큰을 등록하면 안 된다(폐기 때 SDK는 토큰 콜백에 nil을 넘겨 캐시가 다시 채워지지 않는다).
    /// 폐기가 실패하면 앱 진입·복귀와 다음 토큰 발급 때 다시 시도한다(`FirebaseClientFactory`).
    static func discardDeviceFCMToken(_ firebaseClient: FirebaseClient, context: String) async {
        firebaseClient.clearCachedToken()
        do {
            try await firebaseClient.deleteFCMToken()
        } catch {
            Log.trace("FCM token deletion after \(context) failed: \(error)", category: .system, level: .error)
        }
    }
}
