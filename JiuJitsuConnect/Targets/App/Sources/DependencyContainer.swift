//
//  DependencyContainer.swift
//  App
//
//  Created by suni on 9/21/25.
//
//  앱의 Composition Root.
//  Repository / FirebaseClient 인스턴스 생명주기(lazy 단일 인스턴스)를 보유하고,
//  TCA Client(`AuthClient`, `UserClient`, `CommunityClient`, `FirebaseClient`) 빌드를 담당한다.
//
//  실제 인스턴스화 로직은 `RepositoryFactory` / `FirebaseClientFactory`로 분리되어 있어
//  본 컨테이너는 의존성 그래프를 조립하는 책임에만 집중한다.
//

import Foundation
import Domain
import Data
import Presentation
import CoreKit

public final class DependencyContainer {
    public static let shared = DependencyContainer()

    private init() {
        // 앱이 시작될 때, CoreKit의 Log 핸들러를 Pulse 핸들러로 설정합니다.
        // Pulse 콘솔은 Debug/Beta 전용이므로 Release에서는 로그를 Pulse 저장소에 쌓지 않는다.
        #if DEBUG || BETA
        Log.handler = PulseLogHandler()
        // 테스트용 서버 전환 뒤 재시작 전에 다시 로그인했다면 저장된 토큰은 지난 서버 것이다.
        // 새 서버에 보내면 세션 만료로 끝나므로, 어떤 요청보다 먼저 지워 로그아웃 상태로 시작한다(#551).
        // 웹 세션 쿠키 · 기기 푸시 토큰은 스플래시가 정리한다.
        if ServerEnvironment.didChangeSinceLastLaunch {
            sharedTokenStorage.clear()
            Log.trace("서버가 바뀌어 저장된 토큰을 지움: \(ServerEnvironment.current.rawValue)", category: .system, level: .info)
        }
        #endif
    }

    // MARK: - Shared Infra (single instance)
    // 401 토큰 갱신 single-flight를 위해 모든 Repository가 동일한 NetworkService(=동일 코디네이터)를
    // 공유한다. TokenStorage도 동일 인스턴스로 묶어 시드/갱신 경로를 일치시킨다.
    private let sharedTokenStorage: TokenStorage = DefaultTokenStorage()
    /// 401 인터셉터의 토큰 갱신/세션 만료를 Presentation(웹뷰 동기화·로그아웃)으로 전달하는 채널.
    private let authSessionEventBroadcaster = AuthSessionEventBroadcaster()
    /// AppDelegate가 받은 푸시 탭을 Presentation(딥링크 라우팅)으로 전달하는 채널.
    private let pushNotificationTapRelay = PushNotificationTapRelay()
    private let pushNotificationArrivalRelay = PushNotificationArrivalRelay()
    /// AppDelegate가 받은 FCM 토큰 교체를 Presentation(서버 재등록)으로 전달하는 채널(#332).
    private let fcmTokenRefreshRelay = FCMTokenRefreshRelay()
    private let beltPromptStorage = BeltPromptStorage()
    private let notificationPromptStorage = NotificationPromptStorage()
    private let guestBrowseStorage = GuestBrowseStorage()
    private let legacyHeaderPatternStorage = LegacyHeaderPatternStorage()
    private lazy var sharedNetworkService: NetworkService = DefaultNetworkService(
        tokenStorage: sharedTokenStorage,
        sessionEventBroadcaster: authSessionEventBroadcaster
    )

    // MARK: - Repositories (lazy single instance)
    private lazy var authRepository: AuthRepository = RepositoryFactory.makeAuthRepository(
        networkService: sharedNetworkService,
        tokenStorage: sharedTokenStorage
    )
    private lazy var userRepository: UserRepository = RepositoryFactory.makeUserRepository(
        networkService: sharedNetworkService,
        tokenStorage: sharedTokenStorage
    )
    private lazy var communityRepository: CommunityRepository = RepositoryFactory.makeCommunityRepository(
        networkService: sharedNetworkService
    )
    private lazy var competitionRepository: CompetitionRepository = RepositoryFactory.makeCompetitionRepository(
        networkService: sharedNetworkService
    )
    private lazy var imageUploadRepository: ImageUploadRepository = RepositoryFactory.makeImageUploadRepository(
        networkService: sharedNetworkService
    )
    private lazy var imageRepository: ImageRepository = RepositoryFactory.makeImageRepository(
        networkService: sharedNetworkService
    )

    // MARK: - Firebase Client (shared instance)
    private lazy var sharedFirebaseClient: FirebaseClient = FirebaseClientFactory.make(
        tokenRefreshRelay: fcmTokenRefreshRelay
    )

    // MARK: - TCA Clients

    public func configureAuthClient() -> AuthClient {
        return AuthClient(
            loginWithGoogle: {
                try await self.authRepository.signInWithGoogle()
            },
            loginWithApple: {
                try await self.authRepository.signInWithApple()
            },
            loginWithKakao: {
                try await self.authRepository.signInWithKakao()
            },
            serverLogin: { user in
                try await self.authRepository.serverLogin(user: user)
            },
            serverLogout: { fcmToken in
                try await self.authRepository.serverLogout(fcmToken: fcmToken)
            },
            signOut: {
                await self.authRepository.signOut()
            },
            autoLogin: {
                try await self.authRepository.autoLogin()
            },
            hasValidToken: {
                self.authRepository.hasValidToken()
            },
            storedAccessToken: {
                self.authRepository.storedAccessToken()
            },
            refreshSession: {
                try await self.authRepository.refreshSession()
            },
            appleAuthorizationCodeForWithdrawal: {
                try await self.authRepository.appleAuthorizationCodeForWithdrawal()
            },
            storedProvider: {
                self.authRepository.storedProvider()
            },
            lastLoginProvider: {
                self.authRepository.lastLoginProvider()
            }
        )
    }

    /// 401 인터셉터가 방송하는 세션 이벤트를 TCA가 구독하기 위한 클라이언트.
    public func configureAuthSessionEventClient() -> AuthSessionEventClient {
        AuthSessionEventClient(events: { [authSessionEventBroadcaster] in
            authSessionEventBroadcaster.events()
        })
    }

    /// 푸시 탭 payload를 TCA가 구독하기 위한 클라이언트.
    public func configurePushNotificationClient() -> PushNotificationClient {
        PushNotificationClient(
            taps: { [pushNotificationTapRelay] in
                pushNotificationTapRelay.taps()
            },
            arrivals: { [pushNotificationArrivalRelay] in
                pushNotificationArrivalRelay.arrivals()
            }
        )
    }

    /// AppDelegate가 푸시 탭 payload를 흘려보내는 발신 창구.
    public func deliverPushNotificationTap(_ payload: PushActionPayload) {
        pushNotificationTapRelay.send(payload)
    }

    /// AppDelegate가 앱을 쓰는 중 알림을 받을 때 부른다(#394).
    public func deliverForegroundNotification() {
        pushNotificationArrivalRelay.send()
    }

    /// AppDelegate가 FCM 토큰을 받을 때마다 부른다. 캐시에 저장하고, 이전 토큰과 달라졌을 때만 TCA로 넘긴다.
    /// Firebase는 앱을 켤 때마다 같은 토큰으로 콜백을 부르고, 처음 받는 토큰은 앱 진입·로그인 sync가 등록하므로
    /// 둘 다 넘기지 않는다 — 넘기면 앱 진입 sync와 같은 등록이 겹친다(#332).
    public func deliverFCMTokenRefresh(_ token: String) {
        let previous = sharedFirebaseClient.loadCachedToken()
        sharedFirebaseClient.cacheToken(token)
        guard let previous, !previous.isEmpty, previous != token else { return }
        fcmTokenRefreshRelay.send(token)
    }

    public func configureUserClient() -> UserClient {
        UserClient(
            signup: { info in
                try await self.userRepository.signup(info: info)
            },
            checkNickname: { info in
                try await self.userRepository.checkNickname(info: info)
            },
            withdrawal: { authorizationCode in
                try await self.userRepository.withdrawal(authorizationCode: authorizationCode)
            },
            fetchUserProfile: {
                try await self.userRepository.fetchUserProfile()
            },
            registerAppInfo: { info in
                _ = try await self.userRepository.registerAppInfo(info: info)
            },
            updateFCMToken: { token in
                let info = await MainActor.run {
                    AppInfo.makeWithCurrentDevice(fcmToken: token)
                }
                _ = try await self.userRepository.registerAppInfo(info: info)
                self.sharedFirebaseClient.cacheToken(token)
            },
            updateNickname: { nickname in
                _ = try await self.userRepository.updateNickname(nickname)
            },
            setProfileImage: { imageFileId in
                _ = try await self.userRepository.setProfileImage(imageFileId: imageFileId)
            },
            requestOwnerVerification: { imageFileId in
                _ = try await self.userRepository.requestOwnerVerification(imageFileId: imageFileId)
            }
        )
    }

    public func configureCommunityClient() -> CommunityClient {
        return CommunityClient(
            fetchProfile: {
                try await self.communityRepository.fetchProfile()
            },
            updateProfile: { profile, section in
                try await self.communityRepository.updateProfile(profile, section: section)
            },
            fetchPublicProfile: { userId in
                try await self.communityRepository.fetchPublicProfile(userId: userId)
            },
            reportUser: { userId, reason, detail in
                try await self.communityRepository.reportUser(userId: userId, reason: reason, detail: detail)
            },
            blockUser: { userId in
                try await self.communityRepository.blockUser(userId: userId)
            },
            unblockUser: { userId in
                try await self.communityRepository.unblockUser(userId: userId)
            }
        )
    }

    public func configureBeltPromptClient() -> BeltPromptClient {
        BeltPromptClient(
            canCheck: { self.beltPromptStorage.canCheck(now: $0) },
            markChecked: { self.beltPromptStorage.markChecked(now: $0) },
            snooze: { self.beltPromptStorage.snooze(now: $0) }
        )
    }

    public func configureLegacyHeaderPatternClient() -> LegacyHeaderPatternClient {
        LegacyHeaderPatternClient(
            load: { self.legacyHeaderPatternStorage.load().flatMap(MyHeaderPattern.init(rawValue:)) },
            clear: { self.legacyHeaderPatternStorage.clear() }
        )
    }

    public func configureNotificationPromptClient() -> NotificationPromptClient {
        NotificationPromptClient(
            canPrompt: { self.notificationPromptStorage.canPrompt(now: $0) },
            snooze: { self.notificationPromptStorage.snooze(now: $0) }
        )
    }

    public func configureGuestBrowseClient() -> GuestBrowseClient {
        GuestBrowseClient(
            isRemembered: { self.guestBrowseStorage.isRemembered() },
            remember: { self.guestBrowseStorage.remember() },
            forget: { self.guestBrowseStorage.forget() }
        )
    }

    public func configureCompetitionClient() -> CompetitionClient {
        CompetitionClient(
            searchCompetitions: { keyword in
                try await self.competitionRepository.searchCompetitions(keyword: keyword)
            }
        )
    }

    public func configureImageUploadClient() -> ImageUploadClient {
        return ImageUploadClient(
            uploadImage: { data, purpose in
                // 1·2단계: CDN(ImageKit) 업로드 → cdnId/imageUrl 확보
                let uploaded = try await self.imageUploadRepository.uploadImage(data, purpose: purpose)
                // 3단계: 우리 서버 등록(POST /api/image) → Int id 발급
                return try await self.imageRepository.registerImage(
                    cdnId: uploaded.cdnId,
                    imageUrl: uploaded.imageUrl
                )
            }
        )
    }

    public func configureImageClient() -> ImageClient {
        return ImageClient(
            registerImage: { cdnId, imageUrl in
                try await self.imageRepository.registerImage(cdnId: cdnId, imageUrl: imageUrl)
            },
            deleteImage: { id in
                try await self.imageRepository.deleteImage(id: id)
            }
        )
    }

    public func configureFirebaseClient() -> FirebaseClient {
        return sharedFirebaseClient
    }

    public func configureAnalyticsClient() -> AnalyticsClient {
        AnalyticsClientFactory.make()
    }

    /// 스플래시 · 앱 복귀 · 설정이 같은 버전 확인 결과를 보도록 한 벌만 둔다(#326).
    private let appVersionPolicyCache = AppVersionPolicyCache()
    private static let dismissedRecommendedVersionKey = "jj.appVersion.dismissed_recommended"

    public func configureAppVersionClient() -> AppVersionClient {
        let service = AppVersionService(networkService: sharedNetworkService)
        let cache = appVersionPolicyCache
        nonisolated(unsafe) let defaults = UserDefaults.standard
        let dismissedKey = Self.dismissedRecommendedVersionKey
        return AppVersionClient(
            currentVersion: {
                Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
            },
            fetchPolicy: {
                let policy = try await service.fetchPolicy()
                cache.store(policy, at: Date())
                return policy
            },
            lastChecked: {
                cache.load()
            },
            dismissedRecommendedVersion: {
                defaults.string(forKey: dismissedKey)
            },
            setDismissedRecommendedVersion: { version in
                defaults.set(version, forKey: dismissedKey)
            },
            storeURL: {
                AppStoreLink.url
            }
        )
    }

    public func configureNoticeClient() -> NoticeClient {
        let noticeService = NoticeService(networkService: sharedNetworkService)
        return NoticeClient(
            hasUnread: {
                try await noticeService.hasUnread()
            },
            fetchSetting: {
                try await noticeService.fetchSetting()
            },
            updateSetting: { setting in
                try await noticeService.updateSetting(setting)
            }
        )
    }
}
