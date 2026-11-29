//
//  FlippableStyleCard.swift
//  Presentation
//
//  Created by suni on 3/14/26.
//

import SwiftUI
import DesignSystem
import Domain

/// 플립 가능한 3D 스타일 카드 컴포넌트
///
/// 좌우 드래그로 앞면/뒷면을 전환할 수 있는 인터랙티브 카드입니다.
/// - 앞면: `StyleCard` (배경 이미지, 아이콘, 설명)
/// - 뒷면: `StyleCardBack` (로고 무늬 회색 바탕 + 로고 + 분류 + 이름)
/// - 제스처: 좌우 드래그로 180도 회전
/// - 첫 등장: 뒷면으로 서 있다가 앞면으로 한 번 돌아, 돌려 볼 수 있는 카드임을 알린다
/// - 힌트: 손대기 전까지 몇 초마다 살짝 들춰 뒷면이 있음을 다시 알린다
/// - 애니메이션: 3D 회전, 동적 섀도우
struct FlippableStyleCard: View {
    let category: String
    let style: any StyleSelectable
    /// 앞면 캐릭터가 맬 띠
    var beltRank: BeltRank?
    /// 앞면이 보이기 시작할 때(첫 회전 시작) 한 번 부른다
    var onRevealed: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var dragAngle: Double
    @State private var cumulativeRotation: Double  // 누적 회전각
    @State private var isIntroPending: Bool
    /// 손으로 한 번이라도 돌려 봤으면 살짝 들춰 보이는 힌트를 멈춘다
    @State private var hasUserTouched = false

    /// - Parameter playsIntro: 뒷면에서 앞면으로 한 번 도는 등장 동작을 할지
    init(
        category: String,
        style: any StyleSelectable,
        beltRank: BeltRank? = nil,
        playsIntro: Bool = false,
        onRevealed: @escaping () -> Void = {}
    ) {
        self.category = category
        self.style = style
        self.beltRank = beltRank
        self.onRevealed = onRevealed
        let initialAngle: Double = playsIntro ? Metrics.flipAngle : 0
        _dragAngle = State(initialValue: initialAngle)
        _cumulativeRotation = State(initialValue: initialAngle)
        _isIntroPending = State(initialValue: playsIntro)
    }
    
    // MARK: - Metrics
    
    private enum Metrics {
        // 제스처 임계값
        static let dragThreshold: CGFloat = 60
        static let velocityThreshold: CGFloat = 30
        
        // 드래그 감도
        static let dragSensitivity: CGFloat = 0.5
        
        // 회전 각도
        static let flipAngle: Double = 180
        
        // 애니메이션
        static let springResponse: Double = 0.45
        static let springDamping: Double = 0.72

        // 등장 회전 — 화면이 다 밀려 들어온 뒤, 끝에서 살짝 흔들리며 멈춘다
        static let introDelay: Duration = .milliseconds(450)
        static let introResponse: Double = 0.8
        static let introDamping: Double = 0.6

        // 들춰 보이는 힌트 — 손대기 전까지 몇 초마다 한쪽으로 살짝 돌았다 제자리로 온다
        static let hintFirstDelay: Duration = .milliseconds(2500)
        static let hintInterval: Duration = .seconds(4)
        static let hintAngle: Double = 35
        static let hintOutDuration: Double = 0.2
        static let hintOutHold: Duration = .milliseconds(200)
        static let hintBackResponse: Double = 0.5
        static let hintBackDamping: Double = 0.55
        static let touchThreshold: CGFloat = 10
        
        // 3D 효과
        static let perspective: Double = 0.4
        
        // 섀도우
        static let shadowRadius1: CGFloat = 6    // Blur 12 → radius 6
        static let shadowRadius2: CGFloat = 14   // Blur 24 → radius 12, spread 4 보정 +2
        static let shadowOpacity1: Double = 0.20
        static let shadowOpacity2: Double = 0.25
        static let shadowOffsetY: CGFloat = 2
        static let shadowOffsetMultiplier: Double = 6
    }
    
    // MARK: - Computed Properties
    
    /// 회전 각도 기반으로 섀도우 강도 계산 (0.0 ~ 1.0)
    /// - 정면/뒷면: 1.0 (최대 강도)
    /// - 옆면(90도): 0.0 (최소 강도)
    private var shadowIntensity: Double {
        let normalized = abs(dragAngle).truncatingRemainder(dividingBy: 180)
        let progress = normalized / 180  // 0 = 정면, 0.5 = 옆면, 1.0 = 뒷면
        return abs(cos(progress * .pi))
    }
    
    /// 회전 시 카드가 옆으로 기울어지면 X 오프셋도 살짝 변화
    private var shadowOffsetX: Double {
        sin(dragAngle * .pi / 180) * Metrics.shadowOffsetMultiplier
    }
    
    // MARK: - Body
    
    var body: some View {
        FlipCard(angle: dragAngle, perspective: Metrics.perspective) {
            StyleCard(style: style, isSelected: true, beltRank: beltRank)
        } back: {
            StyleCardBack(category: category, style: style)
        }
        // Shadow 1 - 기본 섀도우 (Blur: 12, Color: #000000 20%)
        .shadow(
            color: Color.black.opacity(Metrics.shadowOpacity1 * shadowIntensity),
            radius: Metrics.shadowRadius1,
            x: shadowOffsetX,
            y: Metrics.shadowOffsetY
        )
        // Shadow 2 - 깊이감 섀도우 (Blur: 24, Spread: 4, Color: #000000 25%)
        .shadow(
            color: Color.black.opacity(Metrics.shadowOpacity2 * shadowIntensity),
            radius: Metrics.shadowRadius2,
            x: shadowOffsetX,
            y: Metrics.shadowOffsetY
        )
        .gesture(
            DragGesture()
                .onChanged { value in
                    handleDragChanged(value)
                }
                .onEnded { value in
                    handleDragEnded(value)
                }
        )
        // 보이는 면의 글자를 한 번에 읽고, 뒤집기 동작도 그 한 요소에 붙인다.
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "카드 뒤집기") { flip(by: Metrics.flipAngle) }
        .task {
            await playIntro()
            await playHints()
        }
    }

    // MARK: - Hint

    /// 손대기 전까지 몇 초마다 카드를 살짝 들춰, 뒤집어 볼 수 있다는 걸 다시 알린다.
    private func playHints() async {
        guard !reduceMotion else { return }
        try? await Task.sleep(for: Metrics.hintFirstDelay)
        // 도는 중에 '동작 줄이기'를 켜면 다음 들춤부터 멈춘다
        while !Task.isCancelled, !hasUserTouched, !reduceMotion {
            await peek()
            try? await Task.sleep(for: Metrics.hintInterval)
        }
    }

    private func peek() async {
        guard !hasUserTouched, !isIntroPending else { return }
        withAnimation(.easeOut(duration: Metrics.hintOutDuration)) {
            dragAngle = cumulativeRotation + Metrics.hintAngle
        }
        try? await Task.sleep(for: Metrics.hintOutHold)
        // 들추는 사이에 손으로 잡았으면 손을 따른다
        guard !hasUserTouched else { return }
        // 화면을 떠나 작업이 끊겨도 기운 채로 남지 않게 제자리로 돌린다
        withAnimation(Task.isCancelled ? nil : .spring(response: Metrics.hintBackResponse, dampingFraction: Metrics.hintBackDamping)) {
            dragAngle = cumulativeRotation
        }
    }

    // MARK: - Intro

    private func playIntro() async {
        guard isIntroPending else {
            onRevealed()
            return
        }
        if reduceMotion {
            reveal(animation: nil)
            return
        }
        try? await Task.sleep(for: Metrics.introDelay)
        // 기다리는 동안 손으로 돌리기 시작했으면 그 동작을 따른다.
        guard !Task.isCancelled, isIntroPending else { return }
        reveal(animation: .spring(response: Metrics.introResponse, dampingFraction: Metrics.introDamping))
    }

    private func reveal(animation: Animation?) {
        isIntroPending = false
        onRevealed()
        withAnimation(animation) {
            cumulativeRotation += Metrics.flipAngle
            dragAngle = cumulativeRotation
        }
    }
    
    // MARK: - Gesture Handlers

    /// 손을 놓은 뒤 · '카드 뒤집기'로 도는 회전. 동작 줄이기에선 등장처럼 돌지 않고 면만 바뀐다.
    private var flipAnimation: Animation? {
        reduceMotion ? nil : .spring(response: Metrics.springResponse, dampingFraction: Metrics.springDamping)
    }

    private func flip(by angle: Double) {
        hasUserTouched = true
        withAnimation(flipAnimation) {
            cumulativeRotation += angle
            dragAngle = cumulativeRotation
        }
    }
    
    /// 드래그 진행 중 처리
    private func handleDragChanged(_ value: DragGesture.Value) {
        // 옆으로 끌어 돌리기 시작했을 때만 '알았다'로 본다. 위아래로 스치는 건 세지 않는다.
        if abs(value.translation.width) > Metrics.touchThreshold { hasUserTouched = true }
        if isIntroPending {
            isIntroPending = false
            onRevealed()
        }
        // 누적 회전각에 드래그 이동량을 더함 (양방향 지원)
        dragAngle = cumulativeRotation + value.translation.width * Metrics.dragSensitivity
    }
    
    /// 드래그 종료 시 처리
    private func handleDragEnded(_ value: DragGesture.Value) {
        let dragDistance = value.translation.width
        // 속도 기반으로 넘길지 복귀할지 판단
        let velocity = value.predictedEndTranslation.width - value.translation.width
        let shouldFlip = abs(dragDistance) > Metrics.dragThreshold || abs(velocity) > Metrics.velocityThreshold
        
        withAnimation(flipAnimation) {
            if shouldFlip {
                // 드래그 방향에 따라 ±180도 회전
                if dragDistance < 0 {
                    cumulativeRotation -= Metrics.flipAngle  // 왼쪽으로 드래그 → 왼쪽 회전
                } else {
                    cumulativeRotation += Metrics.flipAngle  // 오른쪽으로 드래그 → 오른쪽 회전
                }
                dragAngle = cumulativeRotation
            } else {
                // 복귀
                dragAngle = cumulativeRotation
            }
        }
    }
}

// MARK: - Preview

#Preview("FlippableStyleCard - Position Top") {
    FlippableStyleCard(
        category: "포지션",
        style: PositionType.top,
        beltRank: .blue
    )
    .padding()
    .background(Color.component.background.default)
}

#Preview("FlippableStyleCard - Position Guard") {
    FlippableStyleCard(
        category: "포지션",
        style: PositionType.guard,
        beltRank: .blue
    )
    .padding()
    .background(Color.component.background.default)
}

#Preview("FlippableStyleCard - Submission ArmLocks") {
    FlippableStyleCard(
        category: "서브미션",
        style: SubmissionType.armLocks,
        beltRank: .blue
    )
    .padding()
    .background(Color.component.background.default)
}

#Preview("FlippableStyleCard - Submission Chokes") {
    FlippableStyleCard(
        category: "서브미션",
        style: SubmissionType.chokes,
        beltRank: .blue
    )
    .padding()
    .background(Color.component.background.default)
}

#Preview("FlippableStyleCard - Technique Takedowns") {
    FlippableStyleCard(
        category: "기술",
        style: TechniqueType.takedowns,
        beltRank: .blue
    )
    .padding()
    .background(Color.component.background.default)
}

#Preview("FlippableStyleCard - Interactive Comparison") {
    struct InteractivePreview: View {
        @State private var selectedType: MyStyleSettingType = .position
        
        var currentStyle: any StyleSelectable {
            switch selectedType {
            case .position: return PositionType.top
            case .submission: return SubmissionType.armLocks
            case .technique: return TechniqueType.takedowns
            }
        }
        
        var body: some View {
            VStack(spacing: 30) {
                // 타입 선택
                Picker("설정 타입", selection: $selectedType) {
                    Text("포지션").tag(MyStyleSettingType.position)
                    Text("서브미션").tag(MyStyleSettingType.submission)
                    Text("기술").tag(MyStyleSettingType.technique)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                
                Text("좌우로 드래그하여 카드를 뒤집어보세요")
                    .font(.pretendard.bodyS)
                    .foregroundColor(.primitive.coolGray.cg500)
                
                // 플립 가능한 카드
                FlippableStyleCard(
                    category: selectedType.title,
                    style: currentStyle,
                    beltRank: .blue
                )
            }
            .padding()
            .background(Color.component.background.default)
        }
    }
    
    return InteractivePreview()
}

#Preview("FlippableStyleCard - All Styles") {
    ScrollView {
        VStack(spacing: 40) {
            Text("포지션 스타일")
                .font(.pretendard.display1)
            
            VStack(spacing: 20) {
                FlippableStyleCard(category: "포지션", style: PositionType.top, beltRank: .blue)
                FlippableStyleCard(category: "포지션", style: PositionType.guard, beltRank: .blue)
            }
            
            Text("서브미션 스타일")
                .font(.pretendard.display1)
                .padding(.top, 20)
            
            VStack(spacing: 20) {
                FlippableStyleCard(category: "서브미션", style: SubmissionType.armLocks, beltRank: .blue)
                FlippableStyleCard(category: "서브미션", style: SubmissionType.chokes, beltRank: .blue)
                FlippableStyleCard(category: "서브미션", style: SubmissionType.legLocks, beltRank: .blue)
            }
            
            Text("기술 스타일")
                .font(.pretendard.display1)
                .padding(.top, 20)
            
            VStack(spacing: 20) {
                FlippableStyleCard(category: "기술", style: TechniqueType.takedowns, beltRank: .blue)
                FlippableStyleCard(category: "기술", style: TechniqueType.sweeps, beltRank: .blue)
            }
        }
        .padding()
    }
    .background(Color.component.background.default)
}
