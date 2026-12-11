//
//  NicknameSettingFeature.swift
//  Presentation
//
//  Created by suni on 10/6/25.
//

import Foundation
import SwiftUI
import ComposableArchitecture
import Domain
import DesignSystem
import CoreKit
import OSLog

@Reducer
public struct NicknameSettingFeature: Sendable {
    
    public init() {}
    
    // 중복 확인은 입력이 바뀌면 버려야 해서 가입·수정 저장(apiCall)과 따로 취소한다.
    private enum CancelID { case apiCall, checkNickname }
    
    // 정규식 객체 재사용을 위한 Static 선언
    // 허용 문자는 한글(완성형)·영문·숫자만 — 공백·`_`·`.` 등 특수문자 불허(정책 2026-10-21, #67).
    private static let nicknameRegex: NSRegularExpression? = {
        let pattern = "^[a-zA-Z0-9가-힣]*$"
        return try? NSRegularExpression(pattern: pattern, options: .caseInsensitive)
    }()
    
    @ObservableState
    public struct State: Equatable, Sendable {
        // MARK: - Core State
        @Presents var alert: AlertState<Alert>?
        
        var mode: Mode
        var nickname: String = ""
        var validationState: ValidationState = .idle
        var validatedNickname: String? = nil
        
        // MARK: - View State
        var isKeyboardVisible: Bool = false
        var isCtaButtonEnabled: Bool = true
        var isTextFieldActive: Bool = false
        // 가입 중 닫기를 눌러 '가입을 그만둘까요?'를 묻는 중(#368)
        var isQuitSignupAlertPresented = false
        // 가입 요청을 보내 결과를 기다리는 중. 이때 그만두면 계정은 만들어지는데 화면만 나가므로 닫기를 막는다.
        var isSigningUp = false
        // 응답을 못 받은 가입 요청(시간 초과 · 연결 끊김)의 닉네임(QA A5-7). 서버엔 계정이 생겼을 수 있다.
        // 서버는 같은 임시 토큰의 가입을 다시 받지 않아(같은 닉네임이면 R0003, 다른 닉네임이면 서버 오류) 그 응답을 보면
        // 이미 가입된 것으로 보고 같은 계정으로 다시 로그인하게 안내한다.
        var uncertainSignupNickname: String?
        // 지금 결과를 기다리는 가입 요청에 실어 보낸 닉네임. 응답이 오기 전에 입력을 고쳐도 보낸 값으로 판단한다.
        var sentSignupNickname: String?

        // MARK: - Passed Data (초기 설정 모드에만 사용)
        let tempToken: String?
        let isMarketingAgreed: Bool?

        // MARK: - Edit Mode
        // 진입 시 닉네임. 입력값이 같으면 서버 요청 없이 MY로 돌아간다(정책 2.2).
        let originalNickname: String?
        
        // 초기 설정 모드 생성자
        public init(tempToken: String, isMarketingAgreed: Bool) {
            self.mode = .initial
            self.tempToken = tempToken
            self.isMarketingAgreed = isMarketingAgreed
            self.originalNickname = nil
        }
        
        // 수정 모드 생성자
        public init(mode: Mode = .edit, nickname: String = "") {
            self.mode = mode
            self.nickname = nickname
            self.tempToken = nil
            self.isMarketingAgreed = nil
            self.originalNickname = nickname
            
            // 수정 모드이고 기존 닉네임이 있으면 텍스트필드를 활성화 상태로 시작
            if mode == .edit && !nickname.isEmpty {
                self.isTextFieldActive = true
            }
        }
    }
    
    public enum Action: BindableAction, Sendable {
        case binding(BindingAction<State>)
        case view(ViewAction)
        case `internal`(InternalAction)
        case delegate(DelegateAction)
        case alert(PresentationAction<Alert>)
        
        public enum ViewAction: Sendable {
            case onAppear
            case viewTapped
            case doneButtonTapped
            case backButtonTapped
            // '가입을 그만둘까요?'의 [그만두기] · [계속하기] · 닫힘(#368)
            case quitSignupConfirmed
            case quitSignupAlertDismissed
        }
        
        public enum InternalAction: Sendable {
            /// 응답이 늦게 와도 검사한 값에만 반영하도록 검사한 닉네임을 함께 싣는다.
            case checkNicknameResponse(nickname: String, TaskResult<Bool>)
            case signupResponse(TaskResult<AuthInfo>)
            case updateNicknameResponse(TaskResult<String>)
        }
        
        public enum DelegateAction: Sendable {
            case signupSuccessful(info: AuthInfo)
            case signupFailed(message: String)
            /// 이미 가입된 계정으로 가입을 다시 보냈는데 영구 정지라 거절됨(U0018, #563) — 부모가 차단 안내를 띄운다.
            case signupBlockedByBan(AccountSanction)
            /// 약관·닉네임에 시간이 걸려 임시 토큰이 만료됨 — 가입을 이어갈 수 없어 로그인부터 다시 해야 한다.
            case signupSessionExpired
            /// 가입 중 닫기 → 그만두기(#368). 받은 쪽이 가입 단계를 비우고 로그인 전 화면으로 돌린다.
            case signupAbandoned
            /// 응답을 못 받은 가입이 서버에선 끝났던 것으로 보임(QA A5-7) — 같은 계정으로 다시 로그인하면 바로 들어간다.
            case signupMayHaveCompleted
            case didUpdateNickname(String)  // 닉네임 수정 저장 완료 — 부모가 화면을 닫고 프로필 반영
            /// 정지 · 영구 차단이라 서버가 닉네임 바꾸기를 거절함(403 U0017, #550). 다시 눌러도 같으니
            /// 부모가 화면을 닫고(닉네임은 그대로) 이유 · 끝나는 때 · 이의 제기를 안내한다(#563).
            case nicknameChangeBlockedBySuspension(AccountSanction)
            case cancel
        }
    }
    
    public enum Alert: Equatable, Sendable {}
    
    // MARK: - Dependencies

    @Dependency(\.userClient) var userClient
    @Dependency(\.dismiss) var dismiss
    @Dependency(\.recentErrorClient) var recentErrorClient
    @Dependency(\.date) var date
    @Dependency(\.analyticsClient) var analyticsClient
    
    public var body: some ReducerOf<Self> {
        BindingReducer()
        
        Reduce { state, action in
            switch action {
            case .view(.onAppear):
                state.isKeyboardVisible = true
                return .none
                
            case .binding(\.nickname):
                if !state.isTextFieldActive && !state.nickname.isEmpty {
                    state.isTextFieldActive = true
                }
                // 가입 결과를 기다리는 동안엔 입력을 고쳐도 CTA를 살리지 않는다 — 가입이 두 번 나가지 않게.
                state.isCtaButtonEnabled = !state.isSigningUp

                // 입력 값이 변경되면 검증 상태 초기화
                // 에러 상태(.invalidLength, .invalidCharacters, .unavailable, .saveFailed)나
                // 성공 상태(.available)에서 다시 입력하면 idle로 리셋
                if state.validationState != .idle {
                    state.validationState = .idle
                    state.validatedNickname = nil
                }
                // 이전 입력값으로 보낸 중복 확인은 결과가 와도 지금 입력과 무관하다.
                return .cancel(id: CancelID.checkNickname)
                
            case .view(.doneButtonTapped):
                guard state.isCtaButtonEnabled, !state.isSigningUp else { return .none }
                
                // 1단계: 로컬 유효성 검사
                if !(2...12).contains(state.nickname.count) {
                    state.validationState = .invalidLength
                    state.isCtaButtonEnabled = false
                    logNicknameRejected()
                    return .none
                }
                
                if !isValid(nickname: state.nickname) {
                    state.validationState = .invalidCharacters
                    state.isCtaButtonEnabled = false
                    logNicknameRejected()
                    return .none
                }
                
                // 2단계: 모드에 따른 분기
                switch state.mode {
                case .edit:
                    // 기존 닉네임 그대로면 서버 요청 없이 MY로 복귀(정책 2.2)
                    if state.nickname == state.originalNickname {
                        return .concatenate(
                            .send(.delegate(.cancel)),
                            .run { _ in await self.dismiss() }
                        )
                    }
                    if state.validationState == .available && state.nickname == state.validatedNickname {
                        // 2차 탭: 중복 검사를 통과한 닉네임으로 최종 저장. 결과가 올 때까지 CTA를 막는다.
                        state.isCtaButtonEnabled = false
                        return .run { [nickname = state.nickname] send in
                            await send(.internal(.updateNicknameResponse(
                                await TaskResult {
                                    try await userClient.updateNickname(nickname)
                                    return nickname
                                }
                            )))
                        }
                        .cancellable(id: CancelID.apiCall)
                    }
                    // 1차 탭: 중복 검사 → 통과 시 '사용 가능' 문구로 전환(정책 2.3)
                    return checkNickname(state.nickname)

                case .initial:
                    // 초기 설정 모드: 기존 회원가입 플로우
                    if state.validationState == .available && state.nickname == state.validatedNickname {
                        // 이미 검증 완료된 닉네임 -> 회원가입 시도
                        guard let tempToken = state.tempToken,
                              let isMarketingAgreed = state.isMarketingAgreed else {
                            return .none
                        }
                        
                        // 이 모드는 약관 시트에서 필수 항목(만 14세 · 이용약관 · 개인정보)을 모두 체크해야 들어온다(#563 P0-4).
                        let info = SignupInfo(
                            tempToken: tempToken,
                            nickname: state.nickname,
                            isMarketingAgreed: isMarketingAgreed,
                            termsVersion: TermsVersion.termsOfService,
                            privacyPolicyVersion: TermsVersion.privacyPolicy,
                            isAgeConfirmed: true
                        )
                        // 결과가 올 때까지 CTA를 막아 연타로 가입이 두 번 나가지 않게 한다.
                        state.isCtaButtonEnabled = false
                        state.isSigningUp = true
                        state.sentSignupNickname = state.nickname
                        return .run { send in
                            await send(.internal(.signupResponse(
                                await TaskResult { try await userClient.signup(info) }
                            )))
                        }
                        .cancellable(id: CancelID.apiCall)
                        
                    } else {
                        // 검증되지 않은 닉네임 -> 중복 검사 시도
                        return checkNickname(state.nickname)
                    }
                }
                
            case .view(.backButtonTapped):
                switch state.mode {
                case .edit:
                    // 부모에 cancel 위임 후 화면 dismiss
                    return .concatenate(
                        .send(.delegate(.cancel)),
                        .run { _ in await self.dismiss() }
                    )
                case .initial:
                    // 잘못 누른 소셜 · 둘러보기만 하려던 사람이 앱을 끄지 않고 나가게 한다(#368).
                    // 나가면 처음부터 다시 가입해야 하니 한 번 묻는다. 가입 요청 중엔 계정이 만들어지는 중이라 막는다.
                    guard !state.isSigningUp else { return .none }
                    state.isKeyboardVisible = false
                    state.isQuitSignupAlertPresented = true
                    return .none
                }

            case .view(.quitSignupConfirmed):
                state.isQuitSignupAlertPresented = false
                return .merge(
                    .cancel(id: CancelID.checkNickname),
                    .send(.delegate(.signupAbandoned))
                )

            case .view(.quitSignupAlertDismissed):
                guard state.isQuitSignupAlertPresented else { return .none }
                state.isQuitSignupAlertPresented = false
                // 계속하면 쓰던 닉네임 그대로 입력을 이어 간다.
                state.isKeyboardVisible = true
                return .none
                
            case let .internal(.checkNicknameResponse(nickname, .success(isAvailable))):
                // 취소가 닿기 전에 도착한 이전 입력값의 응답은 버린다.
                guard nickname == state.nickname else { return .none }
                // 응답을 못 받은 가입의 닉네임이 이제 사용 중이면 그 가입이 끝난 것이다(QA A5-7).
                if !isAvailable, state.mode == .initial, nickname == state.uncertainSignupNickname {
                    return .send(.delegate(.signupMayHaveCompleted))
                }
                if isAvailable {
                    state.validationState = .available
                    state.validatedNickname = nickname
                } else {
                    state.validationState = .unavailable
                    state.isCtaButtonEnabled = false
                    logNicknameRejected()
                }
                return .none
                
            case let .internal(.checkNicknameResponse(nickname, .failure(error))):
                guard nickname == state.nickname else { return .none }
                return handleError(state: &state, error: error)
                
            case let .internal(.signupResponse(.success(info))):
                state.isSigningUp = false
                return .send(.delegate(.signupSuccessful(info: info)))

            case let .internal(.signupResponse(.failure(error))):
                state.isSigningUp = false
                let sentNickname = state.sentSignupNickname ?? state.nickname
                state.sentSignupNickname = nil
                // 임시 토큰 만료(403 A0003)는 다시 눌러도 계속 실패하므로 재시도 대신 로그인부터 다시 안내한다.
                if case .apiError(code: .expiredToken, message: _) = error as? DomainError {
                    return .send(.delegate(.signupSessionExpired))
                }
                // 앞서 응답을 못 받은 가입이 있었는데 다시 보낸 가입이 중복 닉네임 · 서버 오류로 거절됨
                // → 앞 가입이 서버에선 끝났다(QA A5-7). 막다른 '이미 사용 중' 대신 다시 로그인하게 한다.
                if let uncertain = state.uncertainSignupNickname,
                   Self.suggestsAlreadySignedUp(error, sentNickname: sentNickname, uncertainNickname: uncertain) {
                    return .send(.delegate(.signupMayHaveCompleted))
                }
                // 일시 오류면 다시 시도할 수 있게 CTA를 살린다(중복·형식 오류는 handleError가 다시 끈다).
                state.isCtaButtonEnabled = true
                guard Self.isUncertainFailure(error) else { return handleError(state: &state, error: error) }
                // 응답을 못 받았다 — 서버엔 계정이 생겼을 수 있다. 다시 누르면 중복 확인을 거치지 않고 같은 닉네임으로
                // 가입을 다시 보내, 그 응답으로 앞 가입이 끝났는지 가린다(QA A5-7). 확인한 닉네임 안내는 그대로 둔다.
                state.uncertainSignupNickname = sentNickname
                let effect = handleError(state: &state, error: error)
                state.validationState = .available
                return effect

            case let .internal(.updateNicknameResponse(.success(nickname))):
                return .send(.delegate(.didUpdateNickname(nickname)))

            case let .internal(.updateNicknameResponse(.failure(error))):
                Log.trace("Failed to update nickname: \(error)", category: .network, level: .error)
                return handleError(state: &state, error: error)
                
            case .view(.viewTapped):
                state.isKeyboardVisible = false
                return .none
                
            case .binding, .alert, .delegate, .view, .internal:
                return .none
            }
        }
        .ifLet(\.$alert, action: \.alert)
    }

    private func checkNickname(_ nickname: String) -> Effect<Action> {
        .run { send in
            await send(.internal(.checkNicknameResponse(
                nickname: nickname,
                await TaskResult { try await userClient.checkNickname(.init(nickname: nickname)) }
            )))
        }
        .cancellable(id: CancelID.checkNickname, cancelInFlight: true)
    }

    /// 서버가 가입을 처리했는지 알 수 없는 실패 — 시간 초과 · 연결 끊김 · 게이트웨이 오류(502~504) ·
    /// 응답을 읽지 못함(서버는 처리했을 수 있음). 앱이 요청을 취소한 경우는 뺀다.
    private static func isUncertainFailure(_ error: Error) -> Bool {
        if error is CancellationError || (error as? URLError)?.code == .cancelled { return false }
        guard let domainError = error as? DomainError else { return true }
        switch domainError {
        case .timeout, .networkUnavailable, .dataParsingFailed, .unknown: return true
        case let .serverError(_, statusCode, _): return (502...504).contains(statusCode ?? 0)
        default: return false
        }
    }

    /// 같은 임시 토큰으로 다시 가입했을 때 '이미 가입됨'을 뜻하는 서버 응답(jiu-jitsu-backend#307).
    /// 같은 닉네임 → R0003(앞 가입이 그 닉네임을 씀), 다른 닉네임 → 소셜 계정 중복으로 서버 오류(5xx).
    /// 닉네임을 바꿔 보낸 가입의 R0003은 그 닉네임을 다른 사람이 쓴다는 뜻이라 보통의 중복 안내로 둔다.
    private static func suggestsAlreadySignedUp(_ error: Error, sentNickname: String, uncertainNickname: String) -> Bool {
        switch error as? DomainError {
        case .apiError(code: .nicknameDuplicated, message: _)?: return sentNickname == uncertainNickname
        // 게이트웨이 오류(502~504)는 가입이 안 됐을 수도 있어 '이미 가입됨'으로 단정하지 않는다.
        case let .serverError(_, statusCode, _)?: return statusCode == 500
        default: return false
        }
    }

    // 정규식 검사 최적화
    private func isValid(nickname: String) -> Bool {
        guard let regex = Self.nicknameRegex else {
            return false
        }
        let range = NSRange(location: 0, length: nickname.utf16.count)
        return regex.firstMatch(in: nickname, options: [], range: range) != nil
    }
    
    private func handleError(state: inout State, error: Error) -> Effect<Action> {
        if state.mode == .edit {
            return handleEditError(state: &state, error: error)
        }
        guard let domainError = error as? DomainError else {
            Log.trace("Unknown API error: \(error)", category: .network, level: .error)
            analyticsClient.logErrorShown(error)
            state.validationState = .networkError
            state.isKeyboardVisible = false
            return .send(.delegate(.signupFailed(message: "잠시 문제가 생겼어요. 다시 시도해 주세요")))
        }
        
        switch domainError {
        case .apiError(let code, _):
            if code == .invalidNickname {
                state.validationState = .invalidCharacters
                state.isCtaButtonEnabled = false
                logNicknameRejected(code)
                return .none
            }
            
            if code == .nicknameDuplicated {
                state.validationState = .unavailable
                state.isCtaButtonEnabled = false
                logNicknameRejected(code)
                return .none
            }

            // 금칙어 — 형식 안내('한글/영문/숫자')를 다시 보여 주면 이미 지킨 규칙이라 이유를 모른다(QA A5-5).
            if code == .forbiddenWord {
                state.validationState = .forbiddenWord
                state.isCtaButtonEnabled = false
                logNicknameRejected(code)
                return .none
            }
            
            state.validationState = .networkError
            state.isKeyboardVisible = false
            return signupFailed(domainError)

        default:
            state.validationState = .networkError
            state.isKeyboardVisible = false
            return signupFailed(domainError)
        }
    }

    /// 가입 실패를 알리고, 오류 코드는 문의 메일용으로 남긴다(#379).
    private func signupFailed(_ error: DomainError) -> Effect<Action> {
        if case let .accountBanned(sanction) = error {
            analyticsClient.logErrorShown(error)
            return .send(.delegate(.signupBlockedByBan(sanction)))
        }
        analyticsClient.logErrorShown(error)
        guard let notice = DomainErrorMapper.authFailure(from: error) else { return .none }
        if let code = notice.code {
            recentErrorClient.record(RecentError(code: code, occurredAt: date.now))
        }
        return .send(.delegate(.signupFailed(message: notice.message)))
    }

    /// 수정 모드는 화면을 닫지 않고 그 자리에서 원인을 안내한다(정책 2.3).
    private func handleEditError(state: inout State, error: Error) -> Effect<Action> {
        if case let .accountSuspended(sanction) = error as? DomainError {
            analyticsClient.logErrorShown(error)
            state.isKeyboardVisible = false
            return .send(.delegate(.nicknameChangeBlockedBySuspension(sanction)))
        }
        if case let .apiError(code, _) = error as? DomainError {
            switch code {
            case .nicknameDuplicated:
                state.validationState = .unavailable
                state.isCtaButtonEnabled = false
                logNicknameRejected(code)
                return .none
            case .invalidNickname:
                state.validationState = .invalidCharacters
                state.isCtaButtonEnabled = false
                logNicknameRejected(code)
                return .none
            case .forbiddenWord:
                state.validationState = .forbiddenWord
                state.isCtaButtonEnabled = false
                logNicknameRejected(code)
                return .none
            default:
                break
            }
        }
        // 네트워크 등 일시 오류는 같은 닉네임으로 다시 시도할 수 있게 CTA를 살려 둔다.
        analyticsClient.logErrorShown(error)
        state.validationState = .saveFailed
        state.validatedNickname = nil
        state.isCtaButtonEnabled = true
        return .none
    }

    /// 닉네임 입력칸 아래 안내(길이 · 문자 · 중복)가 뜸 — 입력 검사 실패(#431). `code`: 서버가 거절한 오류 코드.
    private func logNicknameRejected(_ code: APIErrorCode? = nil) {
        analyticsClient.logEvent(.errorShown(.validation, code: code?.rawValue, field: .nickname))
    }
}

// MARK: - Validation State & View Helpers
public extension NicknameSettingFeature {
    enum Mode: Equatable, Sendable {
        case initial  // 최초 설정 (회원가입)
        case edit     // 수정
        
        var headerTitle: String {
            switch self {
            case .initial:
                return ""  // 최초 설정은 닫기(뒤로가기)만 둔다(#368)
            case .edit:
                return "닉네임 수정"
            }
        }

        /// CTA 문구 — 수정은 '수정'(정책 2.3), 가입은 '확인'
        var ctaTitle: String {
            switch self {
            case .initial: return "확인"
            case .edit: return "수정"
            }
        }
    }
    
    enum ValidationState: Equatable, Sendable {
        case idle
        case available
        case unavailable
        case invalidLength
        case invalidCharacters
        case forbiddenWord  // 서버 금칙어(C0016, QA A5-5)
        case networkError
        case saveFailed  // 수정 모드에서 중복 검사·저장이 일시 오류로 실패
    }
}

public extension NicknameSettingFeature.ValidationState {
    func message(in mode: NicknameSettingFeature.Mode) -> String {
        switch self {
        case .idle, .networkError:
            // 수정 상황은 안내 문구를 따로 둔다(정책 2.1)
            return mode == .edit ? "어떻게 수정할까요?" : "어떻게 불러 드리면 될까요?"
        case .available:
            return "사용할 수 있는 닉네임이에요"
        case .unavailable:
            return "이미 사용 중인 닉네임이에요"
        case .invalidLength, .invalidCharacters:
            return "한글/영문/숫자,\n2~12자로 작성해 주세요"
        case .forbiddenWord:
            return "사용할 수 없는 단어가\n들어 있어요"
        case .saveFailed:
            return "잠시 문제가 생겼어요.\n다시 시도해 주세요"
        }
    }
    
    var messageColor: Color {
        switch self {
        default:
            return Color.component.textfieldDisplay.`default`.title
        }
    }
    
    var textColor: Color {
        switch self {
        // 연결 오류는 입력이 틀린 게 아니라 입력한 글자를 그대로 진하게 둔다 — 회색이면 지워진 것처럼 보인다(QA A5-6).
        case .idle, .available, .saveFailed, .networkError:
            return Color.component.textfieldDisplay.focus.text
        case .unavailable, .invalidLength, .invalidCharacters, .forbiddenWord:
            return Color.component.textfieldDisplay.default.placeholder
        }
    }
}
