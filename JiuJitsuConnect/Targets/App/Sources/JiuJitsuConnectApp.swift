import UIKit
import SwiftUI
import Combine
import ComposableArchitecture
import Presentation
import GoogleSignIn
import KakaoSDKAuth
#if DEBUG || BETA
import PulseUI
import DesignSystem
#endif

@main
struct JiuJitsuConnectApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        AppConfigurator.configureExternalSDKs()
    }

    // App 본문은 다시 계산될 수 있어, Store는 처음 그릴 때 한 번만 만들고 그 뒤로는 같은 것을 쓴다.
    // 만드는 때(첫 본문)는 그대로 둔다 — Firebase 설정이 AppDelegate 뒤에 오는 순서를 바꾸지 않는다.
    @MainActor private static var store: StoreOf<AppFeature>?

    var body: some Scene {
        WindowGroup {
            AppView(store: sharedStore())
                .onOpenURL { url in
                    if AuthApi.isKakaoTalkLoginUrl(url) {
                        _ = AuthController.handleOpenUrl(url: url)
                    } else {
                        GIDSignIn.sharedInstance.handle(url)
                    }
                }
                .modifier(PulseConsoleOnShakeModifier())
                .modifier(DesignSystemCatalogOnLaunchModifier())
        }
    }
    
    private func sharedStore() -> StoreOf<AppFeature> {
        if let store = Self.store { return store }
        let store = createStore()
        Self.store = store
        return store
    }

    // Store 생성 함수
    private func createStore() -> StoreOf<AppFeature> {
        // 테스트 환경이 아닐 때만 Live 의존성 주입
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            let firebaseClient = DependencyContainer.shared.configureFirebaseClient()
            firebaseClient.configure()
            return Store(
                initialState: AppFeature.State(),
                reducer: { AppFeature() },
                withDependencies: {
                    $0.firebaseClient = firebaseClient
                    $0.analyticsClient = DependencyContainer.shared.configureAnalyticsClient()
                    $0.authClient = DependencyContainer.shared.configureAuthClient()
                    $0.userClient = DependencyContainer.shared.configureUserClient()
                    $0.communityClient = DependencyContainer.shared.configureCommunityClient()
                    $0.competitionClient = DependencyContainer.shared.configureCompetitionClient()
                    $0.beltPromptClient = DependencyContainer.shared.configureBeltPromptClient()
                    $0.notificationPromptClient = DependencyContainer.shared.configureNotificationPromptClient()
                    $0.guestBrowseClient = DependencyContainer.shared.configureGuestBrowseClient()
                    $0.legacyHeaderPatternClient = DependencyContainer.shared.configureLegacyHeaderPatternClient()
                    $0.imageUploadClient = DependencyContainer.shared.configureImageUploadClient()
                    $0.imageClient = DependencyContainer.shared.configureImageClient()
                    $0.authSessionEventClient = DependencyContainer.shared.configureAuthSessionEventClient()
                    $0.noticeClient = DependencyContainer.shared.configureNoticeClient()
                    $0.appVersionClient = DependencyContainer.shared.configureAppVersionClient()
                    $0.pushNotificationClient = DependencyContainer.shared.configurePushNotificationClient()
                }
            )
        } else {
            // 테스트 환경에서는 기본 testValue 사용
            return Store(
                initialState: AppFeature.State(),
                reducer: { AppFeature() }
            )
        }
    }
    
}

// TODO: - Clean Architecture에 코드 위치 수정
// MARK: - Debug/Beta 전용 HAND SHAKE LOG VIEW
// 네트워크 요청·응답 로그가 일반 사용자에게 노출되지 않도록 Release에서는 컴파일에서 제외한다.

/// 흔들기로 Pulse 로그 콘솔을 띄운다. Release에서는 아무것도 하지 않는다.
struct PulseConsoleOnShakeModifier: ViewModifier {
    #if DEBUG || BETA
    @State private var isPresented = false
    @State private var isCatalogPresented = false

    func body(content: Content) -> some View {
        content
            .onShake {
                isPresented = true
            }
            .sheet(isPresented: $isPresented) {
                NavigationView {
                    ConsoleView()
                        .toolbar {
                            // 디자인 시스템 카탈로그로 가는 길. 로그 콘솔과 같은 Debug·Beta 전용 자리에 둔다.
                            ToolbarItem(placement: .topBarLeading) {
                                Button("디자인 시스템") { isCatalogPresented = true }
                            }
                        }
                }
                .fullScreenCover(isPresented: $isCatalogPresented) {
                    DesignSystemCatalogView(onClose: { isCatalogPresented = false })
                }
            }
    }
    #else
    func body(content: Content) -> some View {
        content
    }
    #endif
}

/// 실행 인자 `-DesignSystemCatalog <문서>` 로 켜면 카탈로그를 바로 띄운다(시뮬레이터 캡처용). Release 에서는 아무것도 하지 않는다.
///
/// 예: `xcrun simctl launch booted <bundle id> -DesignSystemCatalog button`
struct DesignSystemCatalogOnLaunchModifier: ViewModifier {
    #if DEBUG || BETA
    // 빈 값으로 넘어오면 열지 않는다(-DesignSystemCatalog "").
    @State private var isPresented = !(UserDefaults.standard.string(forKey: "DesignSystemCatalog") ?? "").isEmpty

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: $isPresented) {
                DesignSystemCatalogView(
                    openingPage: UserDefaults.standard.string(forKey: "DesignSystemCatalog"),
                    onClose: { isPresented = false }
                )
            }
    }
    #else
    func body(content: Content) -> some View {
        content
    }
    #endif
}

#if DEBUG || BETA
// 쉐이크 이벤트를 SwiftUI로 전달하기 위한 Notification 이름 정의
extension NSNotification.Name {
    static let deviceDidShake = NSNotification.Name("deviceDidShakeNotification")
}

// UIWindow를 서브클래싱하여 motionEnded 이벤트를 재정의
class ShakeDetectingWindow: UIWindow {
    override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        // First Responder가 누구든 상관없이, 윈도우 레벨에서 이벤트를 먼저 받음
        if motion == .motionShake {
            // NotificationCenter를 통해 앱 전체에 쉐이크 이벤트를 방송
            NotificationCenter.default.post(name: .deviceDidShake, object: nil)
        }
        // 이벤트를 Responder Chain의 다음 객체로 전달하여 기본 동작을 유지
        super.motionEnded(motion, with: event)
    }
}

// SwiftUI 뷰에 적용하여 윈도우를 찾아 클래스를 교체하는 ViewModifier
struct ShakeObserverModifier: ViewModifier {
    // 한 번만 실행되도록 보장하기 위한 상태 변수
    @State private var isConfigured = false

    func body(content: Content) -> some View {
        // isConfigured가 false일 때만 아래 로직을 실행
        if !isConfigured {
            // content 뷰의 배경에 보이지 않는 뷰를 추가하여 window에 접근
            content.background(WindowFinder(isConfigured: $isConfigured))
        } else {
            // 설정이 완료되면 content만 반환
            content
        }
    }
}

// 실제 윈도우를 찾는 로직을 담은 UIViewRepresentable
private struct WindowFinder: UIViewRepresentable {
    @Binding var isConfigured: Bool

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        // 뷰가 화면에 추가되는 시점을 기다리기 위해 투명하게 설정
        view.backgroundColor = .clear
        
        // 비동기적으로 메인 스레드에서 윈도우를 찾도록 예약
        DispatchQueue.main.async {
            // 이 뷰를 포함하는 UIWindow를 찾음
            guard let window = view.window else { return }
            
            // 윈도우의 클래스가 이미 우리가 만든 커스텀 클래스가 아니라면 교체
            if !(window is ShakeDetectingWindow) {
                // object_setClass를 사용하여 런타임에 윈도우의 클래스를 교체 (스위즐링과 유사)
                object_setClass(window, ShakeDetectingWindow.self)
            }
            
            // 설정 완료 플래그를 true로 변경
            self.isConfigured = true
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

// .onShake(perform:)을 대체할 새로운 Modifier
extension View {
    func onShake(onShake: @escaping () -> Void) -> some View {
        // Notification을 Combine Publisher로 변환하여 수신
        self.onReceive(NotificationCenter.default.publisher(for: .deviceDidShake)) { _ in
            onShake()
        }
        // ShakeObserverModifier를 적용하여 윈도우 설정을 트리거
        .modifier(ShakeObserverModifier())
    }
}
#endif
