//
//  SeoulDateText.swift
//  Presentation
//
//  제재 · 탈퇴 · 수신 동의 안내의 날짜 글자(#563, #355). 서버가 서울 시각으로 처리하므로 서울 달력으로 쓴다 —
//  기기 시간대를 따르면 해외에서 날짜가 하루 밀린다.
//

import Foundation

enum SeoulDateText {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        return calendar
    }

    /// "12월 20일 15:00" — 제재 안내는 정책 문구가 24시간 시각을 정해 두었다(웹과 같음).
    static func monthDayTime(_ date: Date) -> String {
        let parts = calendar.dateComponents([.month, .day, .hour, .minute], from: date)
        let time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        return "\(parts.month ?? 1)월 \(parts.day ?? 1)일 \(time)"
    }

    /// "12월 13일"
    static func monthDay(_ date: Date) -> String {
        let parts = calendar.dateComponents([.month, .day], from: date)
        return "\(parts.month ?? 1)월 \(parts.day ?? 1)일"
    }

    /// "2026년 12월 10일"
    static func fullDate(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)년 \(parts.month ?? 1)월 \(parts.day ?? 1)일"
    }

    /// "2026.12.11" — 수신 동의 결과 통지의 날짜(#355).
    static func dotted(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d.%02d.%02d", parts.year ?? 0, parts.month ?? 1, parts.day ?? 1)
    }

    /// `date`부터 `days`일 뒤(서울 달력).
    static func adding(days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date.addingTimeInterval(TimeInterval(days) * 24 * 60 * 60)
    }
}
