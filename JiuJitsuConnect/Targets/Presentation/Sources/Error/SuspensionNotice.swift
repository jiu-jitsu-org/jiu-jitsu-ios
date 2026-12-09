//
//  SuspensionNotice.swift
//  Presentation
//
//  정지 · 영구 차단된 계정의 거절 안내(#550). 문구는 웹(jiu-jitsu-frontend#702)과 같게 둔다.
//

import Foundation

enum SuspensionNotice {
    /// 닉네임 · 프로필 사진 바꾸기를 서버가 정지로 거절했을 때.
    /// - 기간 정지: "이용이 제한된 계정이에요. 12월 20일 오후 3시까지 프로필을 바꿀 수 없어요."
    /// - 영구 차단(끝나는 때 없음): "이용이 제한된 계정이라 프로필을 바꿀 수 없어요."
    static func profileChangeBlocked(until: Date?) -> String {
        let blocked = "프로필을 바꿀 수 없어요"
        guard let until else { return keepingWordsTogether("이용이 제한된 계정이라 \(blocked).") }
        return keepingWordsTogether("이용이 제한된 계정이에요. \(untilText(until))까지 \(blocked).")
    }

    /// 띄어쓰기에서만 줄을 나누게 한다(웹의 `word-break: keep-all`). 그냥 두면 토스트가 한글 글자 사이 아무 데서나 끊어
    /// "11시 53 / 분까지"처럼 숫자와 단위가 갈린다. 단어 안 글자 사이에 줄바꿈 금지 문자(U+2060, 보이지 않음)를 넣는다.
    static func keepingWordsTogether(_ text: String) -> String {
        text.split(separator: " ", omittingEmptySubsequences: false)
            .map { $0.map(String.init).joined(separator: "\u{2060}") }
            .joined(separator: " ")
    }

    /// "M월 d일 오전/오후 h시"(서울 시각, 웹과 같게). 분이 0이 아니면 "h시 m분"까지 쓴다 —
    /// 끝나는 때를 시로 내려 적으면 아직 풀리지 않은 시각을 풀린다고 말하게 된다. 0시는 "오전 12시", 12시는 "오후 12시".
    static func untilText(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        let parts = calendar.dateComponents([.month, .day, .hour, .minute], from: date)
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0
        let meridiem = hour < 12 ? "오전" : "오후"
        let hour12 = hour % 12 == 0 ? 12 : hour % 12
        let minuteText = minute == 0 ? "" : " \(minute)분"
        return "\(parts.month ?? 1)월 \(parts.day ?? 1)일 \(meridiem) \(hour12)시\(minuteText)"
    }
}
