//
//  SanctionNotice.swift
//  Presentation
//
//  정지 · 영구 정지 안내 문구와 이의 제기 메일(#550, #563).
//  정지 안내는 웹(jiu-jitsu-frontend#717 `account-suspension.ts`)과 같은 말을 쓴다.
//

import ComposableArchitecture
import Domain
import Foundation
import UIKit
import CoreKit
import DesignSystem

enum SanctionNotice {
    /// 이의 제기 · 영구 정지 회원의 탈퇴 신청을 받는 메일(이용약관 · 운영정책).
    static let appealEmail = SupportContact.email ?? "jiujitsulab.team@gmail.com"

    // MARK: - 정지(U0017)

    /// 쓰기가 정지로 막혔을 때의 알럿. 기간 정지는 끝나는 때를 제목에, 영구 정지(끝나는 때 없음)는 제목만 다르다.
    /// - 제목: "12월 20일 15:00까지 제한돼요" / "계정 이용이 영구히 제한됐어요"
    /// - 본문: "운영정책 위반(욕설·비방) 때문이에요. 이의는 12월 13일부터 7일 안에 메일로 알려 주세요."
    static func suspensionTitle(_ sanction: AccountSanction) -> String {
        guard let until = sanction.until else { return "계정 이용이 영구히 제한됐어요" }
        return "\(SeoulDateText.monthDayTime(until))까지 제한돼요"
    }

    static func suspensionMessage(_ sanction: AccountSanction) -> String {
        let appealFrom = sanction.startedAt.map(SeoulDateText.monthDay) ?? "제한된 날"
        return "\(violationPhrase(sanction)) 때문이에요. 이의는 \(appealFrom)부터 7일 안에 메일로 알려 주세요."
    }

    // MARK: - 영구 정지(U0018) 차단

    static let banTitle = "계정 이용이 제한됐어요"

    /// 로그인이 막힌 회원에게 이유 · 이의 제기 · 탈퇴 방법을 알린다. 앱 안 탈퇴 버튼은 서버 경로가 생긴 뒤에 붙인다(#563).
    static func banMessage(_ sanction: AccountSanction) -> String {
        let since = sanction.startedAt.map { "\(SeoulDateText.fullDate($0))부터 " } ?? ""
        return """
        \(violationPhrase(sanction))으로 \(since)계정 이용이 영구히 제한됐어요.

        이 결정에 이의가 있으면 제한된 날부터 7일 안에 \(appealEmail) 으로 닉네임과 가입한 로그인 방법을 적어 보내 주세요. 7일 안에 답변드려요.
        탈퇴를 원하면 같은 메일로 알려 주세요.
        """
    }

    // MARK: - 메일

    enum MailKind {
        case suspension
        case ban(provider: SNSProvider?)
    }

    /// 운영자가 계정을 찾을 수 있게 적을 것을 미리 채운다. 로그인이 막힌 회원은 닉네임을 앱이 몰라 칸만 둔다.
    static func appealMailURL(_ kind: MailKind) -> URL? {
        let subject: String
        let body: String
        switch kind {
        case .suspension:
            subject = "이용 제한 이의 제기"
            body = "닉네임:\n가입한 로그인 방법(카카오 · Apple 등):\n이의 내용:\n"
        case let .ban(provider):
            subject = "계정 이용 제한 이의 제기 · 탈퇴 신청"
            let method = provider?.displayName ?? ""
            body = "닉네임:\n가입한 로그인 방법: \(method)\n이의 내용 또는 탈퇴 신청:\n"
        }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = appealEmail
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body)
        ]
        return components.url
    }

    /// 메일 앱으로 이의 제기 메일을 연다. 메일 앱이 없으면 문의하기와 같게 주소를 복사해 두고 `false`.
    static func openAppealMail(_ kind: MailKind, openURL: OpenURLEffect) async -> Bool {
        if let url = appealMailURL(kind), await openURL(url) {
            return true
        }
        Log.trace("이의 제기 메일을 열지 못함(메일 앱 없음 등)", category: .view, level: .error)
        await MainActor.run { UIPasteboard.general.string = appealEmail }
        return false
    }

    // MARK: - 알럿

    /// 영구 정지 차단 알럿. 로그인 화면과 탭(사용 중 차단)이 같은 모양을 쓴다.
    /// 이유 · 이의 제기 · 탈퇴 방법을 다 읽어야 해 본문 줄 수를 막지 않는다.
    static func banAlertConfiguration(
        _ sanction: AccountSanction,
        onMail: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) -> AppAlertConfiguration {
        AppAlertConfiguration(
            title: banTitle,
            message: banMessage(sanction),
            primaryButton: .init(title: "메일 보내기", style: .primary, action: onMail),
            secondaryButton: .init(title: "확인", style: .neutral, action: onClose),
            messageLineLimit: nil
        )
    }

    /// 정지 중 쓰기가 막혔을 때의 알럿(웹 #717과 같은 모양).
    static func suspensionAlertConfiguration(
        _ sanction: AccountSanction,
        onMail: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) -> AppAlertConfiguration {
        AppAlertConfiguration(
            title: suspensionTitle(sanction),
            message: suspensionMessage(sanction),
            primaryButton: .init(title: "메일로 문의", style: .primary, action: onMail),
            secondaryButton: .init(title: "닫기", style: .neutral, action: onClose),
            messageLineLimit: nil
        )
    }

    /// 메일 앱을 열지 못했을 때의 안내. 토스트마다 새 id가 필요해 매번 만든다.
    static var mailAddressCopiedToast: ToastState {
        ToastState(message: "메일 앱을 열 수 없어 메일 주소를 복사했어요", status: .info)
    }

    // MARK: - 사유 · 날짜

    /// 기타는 운영자가 적은 사유를 이만큼에서 말줄임한다(웹과 같음). 알럿 본문이 넘치지 않게 한다.
    private static let reasonDetailMaxLength = 12

    /// "운영정책 위반(욕설·비방)" — 사유를 모르면 괄호 없이.
    static func violationPhrase(_ sanction: AccountSanction) -> String {
        guard let label = reasonLabel(sanction) else { return "운영정책 위반" }
        return "운영정책 위반(\(label))"
    }

    /// 백엔드 제재 알림(`AdminUserService.reasonLabel`) · 웹과 같은 말.
    private static func reasonLabel(_ sanction: AccountSanction) -> String? {
        switch sanction.reason {
        case .profanity: return "욕설·비방"
        case .advertising: return "광고·홍보"
        case .obscene: return "음란·부적절 콘텐츠"
        case .provocation: return "분쟁 유도"
        case .hate: return "혐오·괴롭힘"
        case .other:
            let detail = sanction.reasonDetail ?? "기타"
            guard detail.count > reasonDetailMaxLength else { return detail }
            return String(detail.prefix(reasonDetailMaxLength)) + "…"
        case nil: return nil
        }
    }
}
