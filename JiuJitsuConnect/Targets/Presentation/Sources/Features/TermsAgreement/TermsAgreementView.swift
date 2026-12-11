//
//  TermsAgreementView.swift
//  Presentation
//
//  Created by suni on 10/3/25.
//

import SwiftUI
import ComposableArchitecture
import DesignSystem
import Domain

public struct TermsAgreementView: View {

    /// 항목 한 줄의 높이. 둘째 줄이 있으면 높다. `LoginView`가 시트 높이를 같은 값으로 계산한다.
    static func rowHeight(for term: TermItem) -> CGFloat {
        term.note == nil ? TermsAgreementRow.oneLineHeight : TermsAgreementRow.twoLineHeight
    }

    @Bindable var store: StoreOf<TermsAgreementFeature>

    public init(store: StoreOf<TermsAgreementFeature>) {
        self.store = store
    }
    
    public var body: some View {
        VStack(spacing: 0) {
            // 상단 핸들
            ZStack {
                Capsule()
                    .fill(Color.component.bottomSheet.selected.container.handle)
                    .frame(width: 40, height: 4)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 24)
            
            // 타이틀
            // 로그인 화면이 흰 상태 막대를 위해 창을 어두운 모드로 요청해 두므로, 기본 글자색에 맡기면 흰 글자가 된다.
            // 다른 시트 제목과 같은 토큰으로 색을 정한다.
            // 시트 높이를 미리 계산하므로 한 줄로 둔다. 좁은 기기에서는 꺾이는 대신 글자를 조금 줄인다.
            Text("OSS를 시작하기 전에 확인해 주세요")
                .font(Font.pretendard.title2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(Color.component.sectionHeader.title)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 24)

            // 동의 항목 리스트
            VStack(spacing: 4) {
                ForEach(
                    self.store.scope(state: \.rows, action: \.rows)
                ) { rowStore in
                    TermsAgreementRowView(store: rowStore)
                        .frame(height: Self.rowHeight(for: rowStore.term))
                }
            }
            .padding(.top, 16)
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
            
            // TODO: - 공통 CTA 컴포넌트로 변경
            // 메인 액션 버튼
            CTAButton(title: store.buttonTitle, action: {
                store.send(.view(.mainButtonTapped))
            })
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 8)
            
        }
        .background(
            Color.component.bottomSheet.selected.container.background
        )
        .fullScreenCover(
            item: $store.scope(state: \.termsWebCover, action: \.termsWebCover)
        ) { termsStore in
            TermsWebViewView(store: termsStore)
        }
    }
}

#Preview("약관 시트") {
    TermsAgreementView(store: Store(initialState: TermsAgreementFeature.State()) {
        TermsAgreementFeature()
    })
}
