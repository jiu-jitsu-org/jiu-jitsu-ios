//
//  CommunityDetailView.swift
//  Presentation
//
//  OPEN_SUBVIEW로 열리는 게시글 상세 풀스크린 웹뷰.
//  웹이 자체 헤더(뒤로가기 포함)를 그리므로 네이티브 내비게이션 바를 숨겨 chromeless로 렌더한다.
//  네이티브는 웹이 응답할 수 없는 로딩/에러 상태에서만 탈출용 뒤로가기를 띄운다(#37).
//  (탭바는 root view의 safeAreaInset에만 붙어 있어 push된 이 화면은 하단까지 풀스크린이다.)
//

import SwiftUI
import ComposableArchitecture
import DesignSystem
import CoreKit

public struct CommunityDetailView: View {
    @Bindable var store: StoreOf<CommunityDetailFeature>

    public init(store: StoreOf<CommunityDetailFeature>) {
        self.store = store
    }

    // 탈출용 뒤로가기는 웹 헤더가 없는 로딩/에러 상태에서만 보인다.
    private var showsBackButton: Bool {
        store.isLoading || store.hasError
    }

    public var body: some View {
        // 외부 ZStack은 safe area를 존중 → 오버레이 뒤로가기를 상태바 아래에 둘 수 있다.
        // (안쪽 웹뷰 레이어만 ignoresSafeArea로 edge-to-edge 확장)
        ZStack(alignment: .topLeading) {
            webViewLayer
            // 로딩 중·오류 화면에만 얹는다. 정상 화면의 뒤로가기는 웹 헤더가 그리므로 여기서 겹쳐 그리면 버튼이 두 개가 된다.
            // 로딩 덮개는 두지 않는다(#299) — 로딩 모습은 웹(스켈레톤)이 맡는다. 다만 웹 헤더의 뒤로가기는 첫 응답 전·
            // 하이드레이션 전엔 없거나 눌리지 않아, 그때까지 빠져나갈 수 있게 이 버튼만 얹는다.
            backButton
                .padding(.leading, 8)
                // 웹 앱바(높이 44)의 뒤로가기와 같은 자리에 둬 로딩 → 렌더 전환 시 버튼이
                // 튀지 않게 한다. 계약이 아니라 시각적 연속성용이라 어긋나도 동작엔 영향 없다.
                .padding(.top, 2)
                .opacity(showsBackButton ? 1 : 0)
                .allowsHitTesting(showsBackButton)
                .accessibilityHidden(!showsBackButton)
        }
        .onWebScreenVisibilityChange { store.send(.view(.visibilityChanged($0))) }
        // chromeless: 네이티브 내비게이션 바를 숨겨 웹 자체 헤더만 보이게 한다.
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        // 웹이 이탈 가드를 켠 동안(작성 중 등)만 스와이프 백을 막고, 막힌 스와이프는 웹 뒤로가기로 넘긴다(#115).
        .background {
            if store.blocksSwipeBack {
                InteractivePopBlocker {
                    store.send(.view(.swipeBackBlocked))
                }
            }
        }
        // 상세는 이미 풀스크린이라 확인 알럿·선택 시트를 로컬에서 그려도 화면 전체가 덮인다.
        .webBridgeDialogs(
            confirmDialog: store.pendingConfirmDialog,
            selectSheet: store.pendingSelectSheet,
            onConfirmButton: { store.send(.view(.confirmDialogButtonTapped($0))) },
            onConfirmDismiss: { store.send(.view(.confirmDialogDismissed)) },
            onSelectSubmit: { store.send(.view(.selectSheetSubmitted(value: $0, customText: $1))) },
            onSelectDismiss: { store.send(.view(.selectSheetDismissed)) }
        )
        .sheet(isPresented: Binding(
            get: { store.isPhotoPickerPresented },
            set: { if !$0 { store.send(.view(.photoPickerDismissed)) } }
        )) {
            WebBridgePhotoPicker(
                selectionLimit: store.pendingPhotoPick?.limit ?? 1,
                onFinishPicking: { store.send(.view(.photoPickerFinished)) },
                onPicked: { store.send(.view(.photosPicked($0))) }
            )
            .ignoresSafeArea()
        }
        // 운영정책 등 `/policies/` 문서(#580) — 설정 약관과 같은 하단 닫기 덮개.
        .fullScreenCover(
            item: $store.scope(state: \.termsWebCover, action: \.termsWebCover)
        ) { termsStore in
            TermsWebViewView(store: termsStore)
        }
    }

    private var webViewLayer: some View {
        ZStack {
            BridgeWebView(
                source: .detail(store.url),
                url: store.url,
                loadToken: store.loadToken,
                accessToken: store.accessToken,
                outbox: store.outbox,
                // 웹 헤더의 뒤로가기(CLOSE_SUBVIEW)로 닫으므로 좌우 스와이프 제스처는 끈다.
                allowsBackForwardNavigationGestures: false,
                // 맨 위에서 당기면 피드와 같은 띠로 다시 불러온다(#432). 댓글을 쓰는 중(키보드 ↑)엔 막히고,
                // 다시 불러오면 쓰던 글이 날아가는 글쓰기·수정 화면엔 붙이지 않는다.
                enablesPullToRefresh: !CommunityDetailFeature.State.isWriteOrEditScreen(store.url),
                // 키보드가 문서를 밀어올려 고정 헤더가 화면 밖으로 나가는 것을 막는다.
                locksDocumentScroll: true,
                // 웹 헤더가 상태바 자리까지 칠한다 — 위쪽 안전 영역을 처음부터 웹에 알린다.
                coversStatusBar: true,
                // 글쓰기·수정은 서브뷰로만 열리므로 사진 선택은 상세 웹뷰만 처리한다.
                // 대회 탭에 쌓인 화면은 대회 상세 신호도 알린다(#250).
                capabilities: store.capabilities,
                entryOrigin: store.entryOrigin,
                isActive: !store.isClosing,
                onLoadingStarted: { store.send(.internal(.loadingStarted)) },
                onLoadingFinished: { store.send(.internal(.loadingFinished)) },
                onLoadingFailed: { store.send(.internal(.loadingFailed($0))) },
                onScreenLoadMeasured: { store.send(.internal(.screenLoadMeasured($0))) },
                onLoadingCommitted: { store.send(.internal(.loadingCommitted)) },
                onWebProcessTerminated: { store.send(.internal(.webProcessTerminated)) },
                onKeyboardVisibilityChanged: { store.send(.internal(.keyboardVisibilityChanged($0))) },
                onBridgeMessage: { store.send(.internal(.bridgeMessageReceived($0))) },
                onOutboundDelivered: { store.send(.internal(.outboundDelivered(id: $0))) }
            )

            // 덮개 없이(#299) 첫 응답 전엔 웹이 아무것도 못 그려 빈 흰 화면만 보이므로, 그동안만 스피너를 얹는다.
            // 첫 응답부터는 웹 스켈레톤이 이어받으므로 옅어지지 않고 바로 걷는다.
            if store.isAwaitingFirstResponse && !store.hasError {
                WebFirstResponseSpinner()
            }

            if store.hasError {
                errorOverlay
            }
        }
        // 키보드 회피로 웹뷰가 줄었다 복귀하는 사이 드러나는 영역까지 흰색을 유지한다.
        // 웹 콘텐츠가 #ffffff이므로 배경도 동일한 흰색으로 둬야 회색 갭이 보이지 않는다.
        .background(Color.primitive.bw.trueWhite)
        // chromeless 일관성: 상단(상태바)·하단(홈 인디케이터) safe area를 모두 무시해
        // 웹뷰를 화면 끝까지 확장한다. 웹이 자체 헤더/툴바로 노치 영역까지 직접 그린다.
        // chained ignoresSafeArea는 합성이 불안정해 .container·.keyboard를 단일 modifier로
        // 한 번에 무시한다. (분리하면 하단 container 무시가 되돌아가 홈 인디케이터에 배경색이 샌다)
        // .keyboard 무시로 SwiftUI 자동 키보드 회피를 끄고, 키보드 대응은 BridgeWebView의
        // keyboardLayoutGuide 한 곳에서만 처리해 이중 보정·애니메이션 충돌을 막는다.
        // ⚠️ 웹 의존성: 웹 HTML <meta viewport>에 viewport-fit=cover, 헤더/툴바에
        //    padding(env(safe-area-inset-top/bottom))을 적용해야 시계·홈인디케이터와 안 겹친다.
        //    (BridgeWebView는 contentInsetAdjustmentBehavior=.never로 safe area 보정을 웹에 위임)
        .ignoresSafeArea([.container, .keyboard], edges: [.top, .bottom])
    }

    // 탈출용 뒤로가기 — 웹 헤더가 못 뜬 상태(로딩/에러)에서도 빠져나갈 수 있게 한다.
    // 스펙은 웹 앱바 뒤로가기와 동일: 아이콘 24x24 / 터치영역 40x40 / 좌측 여백 8.
    private var backButton: some View {
        Button {
            store.send(.view(.backTapped))
        } label: {
            Assets.Common.Icon.chevronLeft.swiftUIImage
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
                .foregroundStyle(Color.component.header.iconButton)
                .frame(width: 40, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("뒤로 가기")
    }

    private var errorOverlay: some View {
        VStack(spacing: 13) {
            VStack(spacing: 4) {
                Text(store.connectionRetry.errorTitle)
                    .font(.pretendard.bodyM)
                    .foregroundStyle(Color.component.errorState.default.titleText)
                if store.hasLostDraft {
                    Text("쓰던 글은 사라졌어요")
                        .font(.pretendard.bodyS)
                        .foregroundStyle(Color.component.errorState.default.descriptionText)
                }
            }
            if !store.hidesRetry {
                Button {
                    store.send(.view(.retryTapped))
                } label: {
                    AppButtonConfiguration(title: "다시 시도", size: .medium)
                }
                .appButtonStyle(.neutral, size: .medium)
                .frame(height: 38)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.component.background.default)
    }
}
