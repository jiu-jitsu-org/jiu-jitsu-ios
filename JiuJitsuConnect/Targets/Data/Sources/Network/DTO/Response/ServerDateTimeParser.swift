//
//  ServerDateTimeParser.swift
//  Data
//
//  서버 일시 문자열 → `Date`. 서버는 대부분 시간대 없는 `LocalDateTime`(서울 시각)으로 준다.
//

import Foundation

enum ServerDateTimeParser {
    /// 읽지 못하면 `nil`.
    /// - 시간대가 붙어 오면(`Z`, `+09:00`) 그대로 읽는다.
    /// - 시간대가 없으면 서버 시각(Asia/Seoul)으로 본다. 소수 초 자릿수가 0~9자리로 달라 초까지만 읽는다.
    static func parse(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }

        let iso = ISO8601DateFormatter()
        for options: ISO8601DateFormatter.Options in [
            [.withInternetDateTime, .withFractionalSeconds],
            [.withInternetDateTime]
        ] {
            iso.formatOptions = options
            if let date = iso.date(from: raw) { return date }
        }

        let local = raw.replacingOccurrences(of: " ", with: "T")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "Asia/Seoul")
        for (format, length) in [("yyyy-MM-dd'T'HH:mm:ss", 19), ("yyyy-MM-dd'T'HH:mm", 16), ("yyyy-MM-dd", 10)] {
            formatter.dateFormat = format
            if let date = formatter.date(from: String(local.prefix(length))) { return date }
        }
        return nil
    }
}
