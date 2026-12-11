import ComposableArchitecture
import DesignSystem
import Foundation
import Domain

@Reducer
public struct AppFeature: Sendable {
    public init() { }

    private enum CancelID: Hashable, Sendable {
        // 푸시 탭 릴레이 구독. 앱 생명주기 내내 유지한다.
        case pushTapObserver
        // 켜 둔 앱을 다시 열 때 버전 재확인(#326)
        case versionRecheck
    }

    @Reducer
    public enum Destination {
        case splash(SplashFeature)
//        case onboarding(OnboardingFeature)
        case appTab(AppTabFeature)
        case login(LoginFeature)
    }

    @ObservableState
    public struct State: Equatable {
        @Presents public var destination: Destination.State? = .splash(.init())
        // 스플래시·로그인 중에 들어온 딥링크 보관소. AppTab이 만들어지는 즉시 소비한다.
        var pendingDeepLink: DeepLink?
        /// 자동 로그인으로 들어온 사람에게 홈 위에 덮어 보여주는 인사 장면. nil이면 장면 없이 홈만 보인다.
        var greeting: Greeting?
        /// 인사 중이라 미뤄 둔 앱 진입 FCM sync. 인사가 끝난 뒤 돌린다(#216). 권한 창은 #333부터 여기서 뜨지 않는다.
        var isLaunchSyncDeferred = false
        /// 꼭 필요한 업데이트(#326). 닫을 수 없는 안내로 앱 전체를 막는다 — 업데이트하면 앱이 새로 켜진다.
        var isUpdateRequired = false
        /// 분석 기록이 쓰는 생명주기 기억(#423)
        var analytics = AnalyticsState()
        /// 이번 실행에서 앱 아이콘을 맞춘 띠. 바깥 nil은 아직 맞추지 않음, 안쪽 nil은 기본 아이콘.
        var appIconBelt: BeltRank??
        /// 이번 실행에서 로그아웃하거나 탈퇴했음. 그 뒤의 게스트 · 로그인 화면만 기본 아이콘으로 되돌린다 —
        /// 앱을 켤 때 잠깐 거치는 게스트 · 로그인 화면은 회원인지 아직 모르는 것이라 아이콘을 건드리지 않는다.
        var hasSignedOutThisRun = false

        public init() {}
    }

    /// 인사 장면 단계. 홈(AppTab)은 처음부터 만들어 두고 화면 아래에 숨겨 두었다가 `covering`에서 올라와 덮는다.
    public enum Greeting: Equatable, Sendable {
        case playing
        case covering
    }

    public enum Action: Sendable {
        case view(ViewAction)
        case `internal`(InternalAction)
        case destination(PresentationAction<Destination.Action>)

        public enum ViewAction: Sendable {
            case onAppear
            /// 앱이 다시 활성화됐다(포그라운드 복귀, 제어 센터 닫힘 등).
            case sceneBecameActive
            /// 앱이 백그라운드로 갔다. 복귀(`app_open`)와 권한 창 · 제어 센터 닫힘을 가르는 데 쓴다(#423).
            case sceneEnteredBackground
            /// 유니버설 링크 수신(`NSUserActivityTypeBrowsingWeb`).
            case deepLinkReceived(URL)
            /// 인사가 끝났거나 눌러서 건너뛰어 홈이 아래에서 올라오기 시작한다.
            case greetingCoverStarted
            /// 홈이 화면을 다 덮었다. 인사 장면을 걷어낸다.
            case greetingFinished
            /// 꼭 필요한 업데이트 안내의 [업데이트](#326)
            case requiredUpdateTapped
        }

        public enum InternalAction: Sendable {
            /// AppDelegate가 릴레이로 넘긴 푸시 탭 payload.
            case pushNotificationTapped(PushActionPayload)
            /// 켜 둔 앱을 다시 열 때 버전을 다시 확인했더니 꼭 필요한 업데이트(#326).
            case updateRequiredOnResume
            /// `app_open`의 입구(푸시 · 링크)를 기다리는 시간이 지남(#423)
            case appOpenSourceWaitElapsed
            /// 맨 위 화면이 잠깐 동안 그대로 있었다 — 화면 기록을 남길 때(#425).
            case screenViewSettled
            /// 앱 아이콘을 바꾸지 못함(앱이 앞에 없을 때 등). 다음 액션에서 다시 맞춘다(#541).
            case appIconApplyFailed
        }
    }

    @Dependency(\.firebaseClient) var firebaseClient
    @Dependency(\.userClient) var userClient
    @Dependency(\.pushNotificationClient) var pushNotificationClient
    @Dependency(\.appVersionClient) var appVersionClient
    @Dependency(\.openURL) var openURL
    @Dependency(\.date) var date
    @Dependency(\.guestBrowseClient) var guestBrowseClient

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {
                // MARK: - DeepLink

            case .view(.onAppear):
                // 푸시 탭은 AppDelegate에서 오므로 View 이벤트가 아닌 릴레이 구독으로 받는다.
                // 콜드 스타트 탭은 릴레이가 보관했다가 이 구독에 바로 흘려준다.
                return .merge(
                    .run { send in
                        for await payload in pushNotificationClient.taps() {
                            await send(.internal(.pushNotificationTapped(payload)))
                        }
                    }
                    .cancellable(id: CancelID.pushTapObserver, cancelInFlight: true),
                    // 오프라인 로그아웃으로 폐기하지 못한 토큰은 게스트로 남아도 이전 계정 푸시를 받으므로
                    // 로그인 여부와 관계없이 앱 진입 때 다시 폐기한다(#269).
                    .run { _ in await firebaseClient.retryPendingTokenDeletion() }
                )

            case .view(.sceneBecameActive):
                // 오프라인 로그아웃으로 폐기하지 못한 토큰을 네트워크가 돌아온 뒤 복귀 때 다시 폐기한다(#269).
                // 로그인 화면에 머문 게스트도 받도록 탭 화면이 아닌 앱 루트에서 한다.
                return .merge(
                    .run { _ in await firebaseClient.retryPendingTokenDeletion() },
                    recheckVersionOnResume(state)
                )

            case .internal(.updateRequiredOnResume):
                state.isUpdateRequired = true
                // 쓰던 화면을 닫는다. 업데이트하면 앱이 새로 켜지므로 돌아올 일이 없다.
                state.destination = nil
                state.greeting = nil
                return .none

            case .view(.requiredUpdateTapped):
                // 안내는 닫지 않는다. 스토어에서 업데이트하지 않고 돌아와도 같은 안내가 남는다.
                guard let storeURL = appVersionClient.storeURL() else { return .none }
                return .run { _ in await openURL(storeURL) }

            case .destination(.presented(.splash(.delegate(.updateRequired)))):
                state.isUpdateRequired = true
                return .none

            case let .view(.deepLinkReceived(url)):
                return .merge(Self.route(url, into: &state), runDeferredLaunchSync(&state))

            case .view(.greetingCoverStarted):
                // 건너뛰기 탭과 시간표가 겹쳐도 덮는 움직임은 한 번만 시작한다
                guard state.greeting == .playing else { return .none }
                state.greeting = .covering
                return .none

            case .view(.greetingFinished):
                state.greeting = nil
                return .merge(
                    runDeferredLaunchSync(&state),
                    .send(.destination(.presented(.appTab(.greetingFinished))))
                )

            case let .internal(.pushNotificationTapped(payload)):
                // 푸시 payload를 공유 링크와 같은 URL로 바꿔 동일 파이프라인에 태운다.
                // 미지원 type은 nil → 앱만 열린 채로 둔다(#28 미지원 값 처리).
                guard let url = PushActionRouter.makeURL(from: payload) else { return .none }
                return .merge(Self.route(url, into: &state), runDeferredLaunchSync(&state))

                // MARK: - Navigation Logic

            case let .destination(.presented(.splash(.delegate(.finishedLaunch(authInfo, isSessionExpired, ban))))):
                if let authInfo = authInfo {
                    // 공유 링크·푸시로 들어왔으면 그 글을 바로 보여줘야 해 인사를 건너뛴다.
                    // 그 밖에는 앱을 열 때마다 튼다(#277)
                    state.greeting = state.pendingDeepLink == nil ? .playing : nil
                    // 인사 중에는 홈이 안 보이는 탭을 띄우지 않게 알려 둔다(#271)
                    state.destination = .appTab(.init(authInfo: authInfo, isGreetingShowing: state.greeting != nil))
                    // 가입 완료 화면에서 [홈으로] 전에 앱을 끄면 didSignup 없이 로그인된 채라, 둘러보기 기록은 여기서도 지운다(#526).
                    let forgetGuestBrowse: Effect<Action> = .run { [guestBrowseClient] _ in guestBrowseClient.forget() }
                    // 앱 진입 FCM sync: 로그인 상태일 때만 실행 (취소되지 않음).
                    // 인사 중이면 인사가 끝날 때까지 미룬다(#216). 권한 창은 #333부터 여기서 뜨지 않는다
                    if state.greeting != nil {
                        state.isLaunchSyncDeferred = true
                        return .merge(Self.consumePendingDeepLink(&state), forgetGuestBrowse)
                    }
                    return .merge(Self.consumePendingDeepLink(&state), launchSync(), forgetGuestBrowse)
                } else if state.pendingDeepLink != nil {
                    // 공유 링크로 들어온 비로그인 사용자. 게시글 상세는 비로그인 접근 가능 정책이라
                    // 로그인 화면을 세우지 않고 게스트로 바로 글을 보여준다.
                    var appTab = AppTabFeature.State(authInfo: .guest)
                    // 로그인이 만료돼 게스트가 된 거라면(푸시는 로그인한 사람에게만 온다) 글 위에 만료 안내를 띄워
                    // 왜 로그아웃됐는지 알리고 [로그인]으로 바로 로그인 창을 연다 — 앱 사용 중 만료 알럿과 같은 것(#373, QA A1-05).
                    // 영구 정지면 만료 대신 차단 안내를 띄운다(#563).
                    appTab.isSessionExpiredAlertPresented = isSessionExpired && ban == nil
                    appTab.banAlert = ban
                    state.destination = .appTab(appTab)
                    return Self.consumePendingDeepLink(&state)
                } else if !isSessionExpired, ban == nil, guestBrowseClient.isRemembered() {
                    // 첫 화면에서 둘러보기를 고른 적이 있으면 로그인 화면을 건너뛴다(#526).
                    // 만료됐으면 기록보다 만료 안내(#373)가 먼저다 — 아래 로그인 화면으로 간다.
                    // 첫 화면을 정해야 해서 Effect가 아니라 여기서 바로 읽는다(UserDefaults 한 번).
                    state.destination = .appTab(.init(authInfo: .guest))
                    return .none
                } else {
                    // 영구 정지면 로그인 화면에 차단 안내를 띄운다(#563).
                    state.destination = .login(.init(banAlert: ban))
                    guard isSessionExpired else { return .none }
                    // 어떤 소셜로 가입했는지 떠올리다 다른 버튼으로 새 계정을 만들지 않게 이유를 알린다(#373).
                    // 로그인 화면의 토스트 타이머를 타도록 상태에 직접 넣지 않고 보낸다.
                    let notice = ToastState(message: SessionExpiryNotice.message, status: .info)
                    return .send(.destination(.presented(.login(.internal(.showToast(notice))))))
                }

            case let .destination(.presented(.login(.delegate(.didLogin(authInfo))))),
                 let .destination(.presented(.login(.delegate(.didSignup(authInfo))))):
                state.destination = .appTab(.init(authInfo: authInfo))
                // 탈퇴 유예 중인 계정을 되살렸으면 새 탭 화면에서 알린다(#385). 탭 안 로그인 창은 AppTab이 직접 알린다.
                let restoredNotice: Effect<Action> = authInfo.userInfo?.deactivatedWithinGrace == true
                    ? .send(.destination(.presented(.appTab(.accountRestored))))
                    : .none
                // 로그인 성공 FCM sync
                return .merge(
                    Self.consumePendingDeepLink(&state),
                    restoredNotice,
                    .run { [guestBrowseClient] _ in guestBrowseClient.forget() },
                    .run { _ in
                        await FCMAppInfoSync.syncAfterLoginSuccess(
                            firebaseClient: self.firebaseClient,
                            userClient: self.userClient
                        )
                    }
                )

            case .destination(.presented(.login(.delegate(.skipLogin)))):
                state.destination = .appTab(.init(authInfo: .guest))
                // 첫 화면의 둘러보기만 남긴다(#526). 앱 안 로그인 창의 같은 버튼은 AppTab의 loginCover라 여기 오지 않는다.
                return .merge(
                    Self.consumePendingDeepLink(&state),
                    .run { [guestBrowseClient] _ in guestBrowseClient.remember() }
                )

            default:
                return .none
            }
        }
        // ifLet runs AFTER parent logic to handle child state
        .ifLet(\.$destination, action: \.destination)
        // 로그인 화면이 동작을 처리한 뒤에 본다(#375). 가입 중에 받아 둔 링크가 있는데 가입 흐름이 끝나 첫 로그인 화면으로
        // 돌아왔으면(그만두기 · 약관 시트 닫기 · 서버 로그인 실패 · 가입 시간 만료) 둘러보기와 같이 게스트로 그 화면을 연다.
        // 로그인 · 가입을 마친 경우는 위에서 이미 탭 화면으로 바뀌어 여기 걸리지 않는다.
        Reduce { state, action in
            guard
                case .destination(.presented(.login)) = action,
                case let .login(login)? = state.destination,
                !login.isSigningUp,
                state.pendingDeepLink != nil
            else { return .none }
            state.destination = .appTab(.init(authInfo: .guest))
            // 가입이 끝났을 수 있거나(QA I-3) 가입 시간이 만료돼(QA I-3b) 첫 화면으로 왔으면, 로그인 화면이 띄우려던 안내가
            // 화면과 함께 사라지므로 탭 화면에서 띄운다.
            let notice: ToastState?
            switch action {
            case .destination(.presented(.login(.path(.element(id: _, action: .nicknameSetting(.delegate(.signupMayHaveCompleted))))))):
                notice = LoginFeature.signupMayHaveCompletedToast
            case .destination(.presented(.login(.path(.element(id: _, action: .nicknameSetting(.delegate(.signupSessionExpired))))))):
                notice = LoginFeature.signupSessionExpiredToast
            default:
                notice = nil
            }
            guard let notice else { return Self.consumePendingDeepLink(&state) }
            return .concatenate(
                Self.consumePendingDeepLink(&state),
                .send(.destination(.presented(.appTab(.internal(.showToast(notice))))))
            )
        }
        // 분석 기록(#423). 화면 흐름은 바꾸지 않고 지나가는 액션만 본다. 맨 위 화면(#425)을 바뀐 뒤 상태로 계산하도록 맨 끝에 둔다.
        Analytics()
        // 띠별 앱 아이콘. 바뀐 뒤 상태로 띠를 보도록 맨 끝에 둔다.
        AppIcon()
    }

    /// 켜 둔 앱을 다시 열 때 마지막 확인 뒤 오래 지났으면 버전을 다시 확인한다(#326).
    /// 다시 열 때는 꼭 필요한 업데이트만 안내한다. 스플래시는 직접 확인하므로 건너뛴다.
    private func recheckVersionOnResume(_ state: State) -> Effect<Action> {
        guard !state.isUpdateRequired, state.destination != nil else { return .none }
        if case .splash? = state.destination { return .none }
        guard appVersionClient.needsRecheck(now: date.now) else { return .none }
        return .run { send in
            guard let policy = try? await appVersionClient.fetchPolicy() else { return }
            if policy.requirement(for: appVersionClient.currentVersion()) == .required {
                await send(.internal(.updateRequiredOnResume))
            }
        }
        .cancellable(id: CancelID.versionRecheck, cancelInFlight: true)
    }

    /// 앱 진입 FCM sync. 이미 허용했을 때만 토큰을 등록한다 — 아직 묻지 않았으면 여기서 묻지 않는다(#333).
    private func launchSync() -> Effect<Action> {
        .run { _ in
            await FCMAppInfoSync.syncOnAppLaunch(
                firebaseClient: self.firebaseClient,
                userClient: self.userClient
            )
        }
    }

    /// 인사가 끝났거나(딥링크로) 접혔으면 미뤄 둔 앱 진입 sync를 돌린다.
    private func runDeferredLaunchSync(_ state: inout State) -> Effect<Action> {
        guard state.isLaunchSyncDeferred, state.greeting == nil else { return .none }
        state.isLaunchSyncDeferred = false
        return launchSync()
    }

    /// 유니버설 링크·커스텀 스킴·푸시 탭이 모두 거치는 단일 진입점.
    private static func route(_ url: URL, into state: inout State) -> Effect<Action> {
        guard let link = DeepLinkParser.parse(url) else { return .none }
        // AppTab이 이미 살아 있으면 바로 흘려보내고, 스플래시·로그인 중이면 진입 직후 소비한다.
        guard case .appTab? = state.destination else {
            state.pendingDeepLink = link
            switch state.destination {
            case .splash?:
                // 스플래시 중이면 최소 노출 시간을 채우지 않고 자동 로그인만 기다려 바로 넘어가게 알린다(#300).
                return .send(.destination(.presented(.splash(.deepLinkPending))))
            case let .login(login)? where !login.isSigningUp:
                // 로그인 화면에 머문 채 링크 · 푸시가 오면 둘러보기와 같이 게스트로 바로 연다(#375) — 꺼진 앱을
                // 비로그인으로 링크로 열 때와 같다. 가입 진행 중이면 흐름을 끊지 않고 보관했다가 가입 · 그만두기 뒤에 연다.
                state.destination = .appTab(.init(authInfo: .guest))
                return Self.consumePendingDeepLink(&state)
            default:
                return .none
            }
        }
        // 인사 중에 링크가 들어오면 인사를 접고 바로 그 화면을 보여준다
        let wasGreeting = state.greeting != nil
        state.greeting = nil
        return .concatenate(
            wasGreeting ? .send(.destination(.presented(.appTab(.greetingFinished)))) : .none,
            .send(.destination(.presented(.appTab(.deepLink(link)))))
        )
    }

    /// 보관 중인 딥링크가 있으면 방금 만들어진 AppTab으로 흘려보낸다.
    private static func consumePendingDeepLink(_ state: inout State) -> Effect<Action> {
        guard let link = state.pendingDeepLink else { return .none }
        state.pendingDeepLink = nil
        return .send(.destination(.presented(.appTab(.deepLink(link)))))
    }
}
// MARK: - Destination Conformances
extension AppFeature.Destination.State: Equatable {}
extension AppFeature.Destination.Action: Sendable {}
