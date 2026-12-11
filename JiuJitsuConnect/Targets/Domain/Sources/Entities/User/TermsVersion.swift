//
//  TermsVersion.swift
//  Domain
//
//  가입 때 동의하는 약관의 버전(#563 P0-4). 시행일을 버전으로 쓴다.
//

import Foundation

/// 약관 문서를 고쳐 다시 동의받아야 하면 여기 시행일을 올린다. 서버는 받은 값을 그대로 회원별로 저장한다.
public enum TermsVersion {
    public static let termsOfService = "2026-12-20"
    public static let privacyPolicy = "2026-12-20"
}
