//
//  NotificationSettingFeature.swift
//  Presentation
//
//  설정 → 알림 (카테고리별 수신 여부 토글) 화면.
//

import ComposableArchitecture
import Domain
import DesignSystem
import CoreKit
import UIKit

@Reducer
public struct NotificationSettingFeature: Sendable {
    public init() {}

    // 연속 토글 시 마지막 상태만 서버에 반영하기 위한 debounce
    private enum CancelID { case fetchSetting, updateSetting, toast, deviceNotification }

    @ObservableState
    public struct State: Equatable, Sendable {
        // 첫 GET 성공 전에는 토글을 스켈레톤으로 표시 (잘못된 초기값 노출 방지).
        // 조회가 실패해도 그대로 둔다 — 서버 값을 모르는 채 토글하면 모든 값을 기본값으로 덮어쓴다.
        var isLoaded: Bool = false

        var isAccountSecurityNotificationEnabled: Bool = true
        var isServiceNoticeNotificationEnabled: Bool = true
        var isCommunityNotificationEnabled: Bool = true
        // 정통망법상 마케팅 알림은 옵트인 → 기본 false
        var isMarketingNotificationEnabled: Bool = false
        // 관심 대회 마감 전날 알림(#255, #281). 서버 기본값과 같이 꺼짐.
        var isCompetitionAlertEnabled: Bool = false
        // 밸런스 게임 결과 알림(#511). 서버 기본값과 같이 켜짐.
        var isBalanceResultNotificationEnabled: Bool = true

        // 서버에 반영된 것으로 확인된 마지막 값. 저장 실패 시 토글을 이 값으로 되돌린다.
        var lastSavedSetting: NoticeSetting?
        // 저장 요청이 디바운스 대기·응답 대기 중인지. 그동안 다시 조회한 값이 화면 값을 덮지 않게 한다.
        var isSaving = false
        // 저장을 시작하거나 끝낼 때마다 1씩 오른다. 다시 조회는 시작할 때의 값을 들고 가, 응답이 올 때 값이 다르면
        // 그 사이 저장이 오갔다는 뜻이라 늦게 온 옛 응답으로 화면·마지막 저장값을 되돌리지 않게 버린다.
        var saveGeneration = 0
        // 마지막 저장 성공 뒤 이 화면에서 관심 대회 · 밸런스 게임 결과 알림을 건드렸는지.
        // 끄고(저장 요청이 서버에 닿음) 곧바로 다시 켜면 화면 값이 마지막 저장값과 같아져도 서버는 꺼짐이라, 값 비교만으로는 빠뜨린다.
        var isCompetitionAlertTouched = false
        var isBalanceResultTouched = false

        var toast: ToastState?
        // 마케팅 정보 알림 수신 동의 · 철회 결과 토스트를 띄우는 중(#355). 토스트가 떠 있는 동안 화면을 나가면
        // 설정 화면이 이어서 띄운다 — 화면과 함께 사라지면 결과 통지를 못 본다.
        var marketingConsentNotice: MarketingConsentNotice?

        // 기기 알림 권한(#333). 서버 알림 설정은 기본으로 켜져 있어, 기기 알림이 꺼진 사람은 켜져 있는데도 알림을 못 받는다.
        // 읽기 전(nil)과 허용이면 배너를 숨긴다.
        var deviceNotificationStatus: NotificationPermissionClient.Status?

        public init() {}

        var showsDeviceNotificationBanner: Bool {
            deviceNotificationStatus == .notDetermined || deviceNotificationStatus == .denied
        }

        /// 화면에는 바뀌었지만 아직 서버 반영이 확인되지 않은 값(디바운스 대기·응답 대기 중).
        /// 화면이 닫히면 이 화면의 저장 요청도 취소되므로, 부모가 닫힐 때 이 값을 대신 저장한다.
        var unsavedSetting: NoticeSettingUpdate? {
            // 저장 대기·진행 중이면 화면 값이 마지막 저장값과 같아도 앞 요청이 서버를 바꿨을 수 있어 함께 넘긴다.
            guard isLoaded, isSaving || currentSetting != lastSavedSetting else { return nil }
            return settingUpdate
        }

        /// 지금 화면 값의 저장 요청. 관심 대회 알림은 웹도, 밸런스 게임 결과 알림은 다른 기기도 바꾸므로 이 화면에서 바꿨을 때만 보낸다(#281, #511).
        fileprivate var settingUpdate: NoticeSettingUpdate {
            NoticeSettingUpdate(
                currentSetting,
                includesCompetition: isCompetitionAlertTouched || isCompetitionAlertEnabled != lastSavedSetting?.competitionEnabled,
                includesBalanceResult: isBalanceResultTouched || isBalanceResultNotificationEnabled != lastSavedSetting?.balanceResultEnabled
            )
        }

        fileprivate var currentSetting: NoticeSetting {
            NoticeSetting(
                securityEnabled: isAccountSecurityNotificationEnabled,
                serviceEnabled: isServiceNoticeNotificationEnabled,
                communityEnabled: isCommunityNotificationEnabled,
                marketingEnabled: isMarketingNotificationEnabled,
                competitionEnabled: isCompetitionAlertEnabled,
                balanceResultEnabled: isBalanceResultNotificationEnabled
            )
        }
    }

    public enum Action: Sendable {
        case view(ViewAction)
        case `internal`(InternalAction)
        case delegate(DelegateAction)
        // 부모가 보내는 서버 값 다시 읽기 요청(#281)
        case settingRefreshRequested

        public enum ViewAction: Sendable {
            case onAppear
            // 아이폰 설정에서 알림을 바꾸고 돌아옴 — 화면은 그대로라 onAppear가 오지 않는다(#333)
            case sceneBecameActive
            case deviceNotificationTurnOnTapped
            case backButtonTapped
            case accountSecurityNotificationToggled(Bool)
            case serviceNoticeNotificationToggled(Bool)
            case communityNotificationToggled(Bool)
            case marketingNotificationToggled(Bool)
            case competitionAlertToggled(Bool)
            case balanceResultNotificationToggled(Bool)
            case toastButtonTapped(ToastState.Action)
        }

        public enum InternalAction: Sendable {
            // generation: 조회를 시작할 때의 saveGeneration
            case fetchSettingResponse(generation: Int, TaskResult<NoticeSetting>)
            // 보낸 요청과 그 결과. 관심 대회 알림을 보냈는지 보고 켬 안내·서버 값 맞추기를 정한다.
            case updateSettingResponse(NoticeSettingUpdate, TaskResult<NoticeSetting>)
            case triggerUpdateSetting
            case showToast(ToastState)
            case toastDismissed
            case deviceNotificationStatusLoaded(NotificationPermissionClient.Status)
            // 기기 알림 켜기로 띄운 시스템 권한 창에 답함(#426). 루트의 분석 기록만 본다.
            case devicePermissionAnswered(granted: Bool)
        }

        public enum DelegateAction: Sendable {
            // '관심 대회 알림'을 켬(#257) → 부모(AppTab)가 웹의 '알림 받기'와 같이 기기 알림 상태를 보고 안내한다.
            case competitionAlertTurnedOn
        }
    }

    @Dependency(\.noticeClient) var noticeClient
    @Dependency(\.dismiss) var dismiss
    @Dependency(\.continuousClock) var clock
    @Dependency(\.notificationPermissionClient) var notificationPermissionClient
    @Dependency(\.firebaseClient) var firebaseClient
    @Dependency(\.userClient) var userClient
    @Dependency(\.openURL) var openURL
    @Dependency(\.analyticsClient) var analyticsClient
    @Dependency(\.date) var date

    public var body: some ReducerOf<Self> {
        Reduce { state, action in
            switch action {

            // MARK: - View Actions

            case .view(.onAppear):
                // 서버에서 카테고리별 수신 여부를 읽는다. 처음 열 때와, 위에 쌓인 화면을 닫고 돌아와 다시 나타날 때 불린다.
                // 이 화면이 열린 채 다른 탭(웹의 '알림 받기')에서 켠 값은 부모가 브리지를 받아 settingRefreshRequested로 다시 읽힌다(#281).
                return .merge(fetchSetting(generation: state.saveGeneration), loadDeviceNotificationStatus())

            case .view(.sceneBecameActive):
                // 조회가 실패한 채면 서버 값도 다시 읽는다. 다시 시도 토스트가 사라지면 스켈레톤에서 빠져나올 길이 없다.
                guard !state.isLoaded else { return loadDeviceNotificationStatus() }
                return .merge(fetchSetting(generation: state.saveGeneration), loadDeviceNotificationStatus())

            case let .internal(.deviceNotificationStatusLoaded(status)):
                state.deviceNotificationStatus = status
                return .none

            case .internal(.devicePermissionAnswered):
                return .none

            case .view(.deviceNotificationTurnOnTapped):
                switch state.deviceNotificationStatus {
                case .notDetermined:
                    // 허용하면 앱 진입과 같은 흐름으로 푸시 등록 · FCM 토큰 발급 · 서버 등록을 잇는다. 이 화면은 로그인해야 열린다.
                    return .run { send in
                        let isGranted = await firebaseClient.requestPermission()
                        await send(.internal(.devicePermissionAnswered(granted: isGranted)))
                        if isGranted {
                            await FCMAppInfoSync.syncOnAppLaunch(firebaseClient: firebaseClient, userClient: userClient)
                        }
                        await send(.internal(.deviceNotificationStatusLoaded(notificationPermissionClient.status())))
                    }
                    .cancellable(id: CancelID.deviceNotification, cancelInFlight: true)
                case .denied:
                    // 앱이 다시 물을 수 없어 이 앱의 알림 설정으로 보낸다. 돌아오면 sceneBecameActive가 다시 읽는다.
                    return .run { _ in
                        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
                        await openURL(url)
                    }
                case .granted, nil:
                    return .none
                }

            case .settingRefreshRequested:
                // 웹이 관심 대회 알림을 서버에 저장했다는 브리지(#281) → 부모가 열려 있는 이 화면에 알린다.
                return fetchSetting(generation: state.saveGeneration)

            case .view(.backButtonTapped):
                return .run { _ in await self.dismiss() }

            case let .view(.accountSecurityNotificationToggled(isOn)):
                // 조회 전·실패 시에는 스켈레톤이라 들어올 일이 없지만, 서버 값을 모르는 채 저장하지 않도록 막는다.
                guard state.isLoaded else { return .none }
                state.isAccountSecurityNotificationEnabled = isOn
                return .send(.internal(.triggerUpdateSetting))

            case let .view(.serviceNoticeNotificationToggled(isOn)):
                guard state.isLoaded else { return .none }
                state.isServiceNoticeNotificationEnabled = isOn
                return .send(.internal(.triggerUpdateSetting))

            case let .view(.communityNotificationToggled(isOn)):
                guard state.isLoaded else { return .none }
                state.isCommunityNotificationEnabled = isOn
                return .send(.internal(.triggerUpdateSetting))

            case let .view(.marketingNotificationToggled(isOn)):
                guard state.isLoaded else { return .none }
                state.isMarketingNotificationEnabled = isOn
                return .send(.internal(.triggerUpdateSetting))

            case let .view(.competitionAlertToggled(isOn)):
                // 다른 토글과 같이 서버에 저장한다(디바운스·실패 시 되돌리기). 꺼도 대회별 알림 설정은 건드리지 않는다.
                // 기기 알림 안내는 저장이 성공한 뒤에 띄운다(updateSettingResponse).
                guard state.isLoaded else { return .none }
                state.isCompetitionAlertEnabled = isOn
                state.isCompetitionAlertTouched = true
                return .send(.internal(.triggerUpdateSetting))

            case let .view(.balanceResultNotificationToggled(isOn)):
                guard state.isLoaded else { return .none }
                state.isBalanceResultNotificationEnabled = isOn
                state.isBalanceResultTouched = true
                return .send(.internal(.triggerUpdateSetting))

            // MARK: - Internal Actions

            case .internal(.triggerUpdateSetting):
                // 연속 토글 시 마지막 상태만 반영 (300ms debounce)
                let update = state.settingUpdate
                state.isSaving = true
                state.saveGeneration += 1
                return .run { send in
                    try await self.clock.sleep(for: .milliseconds(300))
                    await send(.internal(.updateSettingResponse(
                        update,
                        await TaskResult { try await noticeClient.updateSetting(update) }
                    )))
                }
                .cancellable(id: CancelID.updateSetting, cancelInFlight: true)

            case let .internal(.fetchSettingResponse(generation, .success(setting))):
                // 첫 로딩은 그대로 쓴다. 이미 불러온 뒤 조회 중에 저장이 오갔으면 이 응답은 옛 값일 수 있어 버린다.
                if state.isLoaded, generation != state.saveGeneration {
                    Log.trace("알림 설정 다시 조회 응답 버림(조회 중 저장이 오감)", category: .network, level: .info)
                    return .none
                }
                // 저장 대기·진행 중인 변경은 다시 조회한 값으로 덮지 않는다. 웹이 바꿨을 수 있는 관심 대회 알림만,
                // 이 화면에서 건드리지 않았을 때 서버 값으로 맞춘다(#281).
                if state.isLoaded, let lastSaved = state.lastSavedSetting,
                   state.isSaving || state.currentSetting != lastSaved {
                    // 밸런스 게임 결과 알림도 다른 기기가 바꿨을 수 있어 같은 방식으로 맞춘다(#511).
                    let adoptsCompetition = !state.isCompetitionAlertTouched
                        && state.isCompetitionAlertEnabled == lastSaved.competitionEnabled
                    let adoptsBalanceResult = !state.isBalanceResultTouched
                        && state.isBalanceResultNotificationEnabled == lastSaved.balanceResultEnabled
                    guard adoptsCompetition || adoptsBalanceResult else { return .none }
                    if adoptsCompetition { state.isCompetitionAlertEnabled = setting.competitionEnabled }
                    if adoptsBalanceResult { state.isBalanceResultNotificationEnabled = setting.balanceResultEnabled }
                    state.lastSavedSetting = NoticeSetting(
                        securityEnabled: lastSaved.securityEnabled,
                        serviceEnabled: lastSaved.serviceEnabled,
                        communityEnabled: lastSaved.communityEnabled,
                        marketingEnabled: lastSaved.marketingEnabled,
                        competitionEnabled: adoptsCompetition ? setting.competitionEnabled : lastSaved.competitionEnabled,
                        balanceResultEnabled: adoptsBalanceResult ? setting.balanceResultEnabled : lastSaved.balanceResultEnabled
                    )
                    return .none
                }
                state.apply(setting)
                state.lastSavedSetting = setting
                state.isLoaded = true
                return .none

            case let .internal(.fetchSettingResponse(_, .failure(error))):
                Log.trace("알림 설정 조회 실패: \(error)", category: .network, level: .error)
                // 이미 불러온 뒤 다시 조회(재진입·브리지)가 실패하면 보이는 값이 그대로 쓸 만하니 로그만 남긴다.
                guard !state.isLoaded else { return .none }
                analyticsClient.logErrorShown(error)
                // 토글은 스켈레톤으로 둔 채 그 자리에서 다시 불러올 수 있게 한다.
                return .send(.internal(.showToast(.init(
                    message: "알림 설정을 불러오지 못했어요",
                    status: .error,
                    button: .init(title: "다시 시도", action: .done)
                ))))

            case let .internal(.updateSettingResponse(update, .success(setting))):
                state.isSaving = false
                state.saveGeneration += 1
                // 관심 대회 알림을 보내지 않았으면 응답 값은 웹이 바꾼 서버 값일 수 있다 — 이 화면에서 건드리지 않았다면 그 값으로 맞춘다.
                // 응답이 왔다는 건 그 뒤 새 토글이 없었다는 뜻(새 토글은 이 요청을 취소한다) — 건드림 표시를 내린다.
                state.isCompetitionAlertTouched = false
                state.isBalanceResultTouched = false
                if update.competitionEnabled == nil,
                   state.isCompetitionAlertEnabled == state.lastSavedSetting?.competitionEnabled {
                    state.isCompetitionAlertEnabled = setting.competitionEnabled
                }
                // 밸런스 게임 결과 알림도 같다(#511).
                if update.balanceResultEnabled == nil,
                   state.isBalanceResultNotificationEnabled == state.lastSavedSetting?.balanceResultEnabled {
                    state.isBalanceResultNotificationEnabled = setting.balanceResultEnabled
                }
                // 이 화면에서 건드린 값은 같아도 보내므로(I-1), 저장 전 값이 꺼짐이었는지 따로 본다.
                let wasCompetitionAlertOff = state.lastSavedSetting?.competitionEnabled != true
                // 마케팅 정보 알림 동의 값이 실제로 바뀌었을 때만 처리 결과를 알린다(#355). 디바운스가 앞 요청을 취소해
                // 빠르게 껐다 켜도 마지막 저장 한 번만 오고, 결국 원래 값이면 처리된 게 없어 알리지 않는다.
                // 날짜는 서버 처리 일시. 응답에 없으면 저장 성공 시각.
                // 알럿은 토글하는 흐름을 막아 토스트로 알린다.
                var consentToast: Effect<Action> = .none
                if let notice = MarketingConsentNotice.processed(
                    from: state.lastSavedSetting?.marketingEnabled, to: setting, now: date.now
                ) {
                    state.marketingConsentNotice = notice
                    consentToast = .send(.internal(.showToast(notice.toast)))
                }
                state.lastSavedSetting = setting
                // 관심 대회 알림을 꺼짐 → 켜짐으로 저장했으면, 기기 알림이 꺼져 있을 때
                // 알림이 오지 않으니 웹의 '알림 받기'와 같은 안내를 부모가 띄운다.
                guard update.competitionEnabled == true, setting.competitionEnabled, wasCompetitionAlertOff else { return consentToast }
                return .merge(consentToast, .send(.delegate(.competitionAlertTurnedOn)))

            case let .internal(.updateSettingResponse(_, .failure(error))):
                state.isSaving = false
                state.saveGeneration += 1
                state.isCompetitionAlertTouched = false
                state.isBalanceResultTouched = false
                Log.trace("알림 설정 저장 실패: \(error)", category: .network, level: .error)
                // 화면 값과 서버 값이 어긋나지 않도록 마지막으로 저장된 값으로 되돌린다(#61).
                if let lastSaved = state.lastSavedSetting {
                    state.apply(lastSaved)
                }
                // 취소된 앞 요청이 이미 서버에 닿았을 수 있어, 되돌린 값이 서버 값과 다를 수 있다 — 서버 값을 한 번 다시 읽는다.
                return .merge(handleError(error), fetchSetting(generation: state.saveGeneration))

            // MARK: - Toast Actions

            case let .internal(.showToast(toastState)):
                // 다른 토스트가 동의 · 철회 결과 토스트를 덮었으면 결과 토스트는 끝난 것으로 본다(나갈 때 이어 띄우지 않게).
                if toastState.message != state.marketingConsentNotice?.message {
                    state.marketingConsentNotice = nil
                }
                state.toast = toastState
                return .run { send in
                    try await self.clock.sleep(for: toastState.duration)
                    await send(.internal(.toastDismissed))
                }
                .cancellable(id: CancelID.toast, cancelInFlight: true)

            case .internal(.toastDismissed):
                state.toast = nil
                state.marketingConsentNotice = nil
                return .cancel(id: CancelID.toast)

            case .delegate:
                return .none

            case .view(.toastButtonTapped):
                // 버튼이 있는 토스트는 조회 실패 안내뿐이라, 아직 못 불러온 상태면 다시 조회한다.
                guard !state.isLoaded else { return .send(.internal(.toastDismissed)) }
                return .merge(.send(.internal(.toastDismissed)), fetchSetting(generation: state.saveGeneration))
            }
        }
    }

    private func loadDeviceNotificationStatus() -> Effect<Action> {
        .run { send in
            await send(.internal(.deviceNotificationStatusLoaded(notificationPermissionClient.status())))
        }
    }

    private func fetchSetting(generation: Int) -> Effect<Action> {
        .run { send in
            await send(.internal(.fetchSettingResponse(
                generation: generation,
                await TaskResult { try await noticeClient.fetchSetting() }
            )))
        }
        .cancellable(id: CancelID.fetchSetting, cancelInFlight: true)
    }

    private func handleError(_ error: Error) -> Effect<Action> {
        analyticsClient.logErrorShown(error)
        guard let domainError = error as? DomainError else {
            return .send(.internal(.showToast(.init(message: APIErrorCode.unknown.displayMessage, status: .error))))
        }
        let displayError = DomainErrorMapper.toDisplayError(from: domainError)
        switch displayError {
        case .toast(let message), .info(let message), .alert(let message):
            return .send(.internal(.showToast(.init(message: message, status: .error))))
        case .none:
            return .none
        }
    }
}

private extension NotificationSettingFeature.State {
    mutating func apply(_ setting: NoticeSetting) {
        isAccountSecurityNotificationEnabled = setting.securityEnabled
        isServiceNoticeNotificationEnabled = setting.serviceEnabled
        isCommunityNotificationEnabled = setting.communityEnabled
        isMarketingNotificationEnabled = setting.marketingEnabled
        isCompetitionAlertEnabled = setting.competitionEnabled
        isBalanceResultNotificationEnabled = setting.balanceResultEnabled
    }
}

/// 마케팅 정보 알림 수신 동의 · 철회 결과 통지(#355). 전송자 · 처리 날짜 · 처리 내용을 토스트로 알린다.
/// 가입 완료 화면도 같은 문구를 쓴다.
public enum MarketingConsentNotice: Equatable, Sendable {
    case agreed(on: Date)
    case withdrawn(on: Date)

    var message: String {
        switch self {
        case let .agreed(date):
            "OSS 마케팅 정보 알림 수신에 동의했어요 (\(SeoulDateText.dotted(date)))"
        case let .withdrawn(date):
            "OSS 마케팅 정보 알림 수신 동의를 철회했어요 (\(SeoulDateText.dotted(date)))"
        }
    }

    /// 저장한 응답(서버 처리 일시)으로 만든다. `previous`와 값이 같으면 처리된 게 없어 nil.
    static func processed(from previous: Bool?, to saved: NoticeSetting, now: Date) -> Self? {
        guard let previous, previous != saved.marketingEnabled else { return nil }
        return saved.marketingEnabled
            ? .agreed(on: saved.marketingAgreedAt ?? now)
            : .withdrawn(on: saved.marketingWithdrawnAt ?? now)
    }

    /// 처리 결과 토스트. 날짜까지 읽게 기본보다 오래 둔다. 토스트마다 새 id가 필요해 매번 만든다.
    var toast: ToastState {
        ToastState(message: message, status: .success, duration: .seconds(4))
    }
}
