//
//  VelvetCardStage.swift
//  Presentation
//
//  기술 카드 회전 무대(#531) — 고른 카드가 가운데서 돌고, 양옆 카드가 비켜 서 있다.
//  움직임 값은 시안(proto/index.html `frame()` · `go()` · 손 처리)을 그대로 옮겼다.
//

import SwiftUI
import DesignSystem
import CoreKit
import Domain

/// 가운데 카드가 계속 돌고, 옆 카드를 누르거나 밀면 스프링으로 가운데 와서 한 바퀴 돌며 떠오른다.
///
/// - 처음 들어올 때(`.intro`): 가운데 카드가 멀리서 세 바퀴 돌며 다가오고 양옆 카드가 미끄러져 들어온다.
/// - 빈 카드에서 처음 골랐을 때(`.select`): 가운데 카드가 한 바퀴 돌며 떠오르고 양옆 카드가 들어온다.
/// - 평소: 18초에 한 바퀴. 가운데 카드를 누르면 멈추고 가까운 면으로 돌아오며, 다시 누르면 다시 돈다.
/// - 좌우로 끌면 손으로 돌린다. 튕기듯 놓으면 그 힘으로 더 돌다가 느려져 같은 방향으로 천천히 돈다.
/// - 아무것도 움직이지 않으면(멈춰 세운 카드) 다시 그리기를 쉰다.
/// - 고른 카드는 화면(스토어)이 정한다. 옆 카드를 누르거나 밀면 `onSelect`로 알리고, 바뀐 `selectedIndex`를 받아 움직인다.
struct VelvetCardStage: View {
    enum Entrance {
        case intro
        case select
    }

    let category: String
    let styles: [any StyleSelectable]
    let selectedIndex: Int
    let beltRank: BeltRank?
    let onSelect: (Int) -> Void

    @State private var model: VelvetStageModel
    @State private var isVisible = false
    @State private var stageWidth: CGFloat = 0
    /// 손이 닿아 있는지. 스크롤에 손을 빼앗겨 `onEnded`가 오지 않아도 false로 돌아와, 그때 손을 뗀 것으로 친다.
    @GestureState private var isTouching = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        category: String,
        styles: [any StyleSelectable],
        selectedIndex: Int,
        beltRank: BeltRank?,
        entrance: Entrance,
        onSelect: @escaping (Int) -> Void
    ) {
        self.category = category
        self.styles = styles
        self.selectedIndex = selectedIndex
        self.beltRank = beltRank
        self.onSelect = onSelect
        _model = State(initialValue: VelvetStageModel(count: styles.count, selected: selectedIndex, entrance: entrance))
    }

    private enum Metrics {
        static let perspective: CGFloat = 1100
        /// 원근 중심 — 시안 무대의 45% 높이(카드 가운데보다 조금 위)
        static let perspectiveOriginY: CGFloat = -29.5
        /// 바닥 그림자 — 카드 아래 18pt, 230×40, 카드보다 60pt 뒤
        static let floorSize = CGSize(width: 230, height: 40)
        static let floorOffsetY: Double = 225 + 18 + 20
        static let floorDepth: Double = -60
        /// 카드 뒤 빛
        static let glowSize = CGSize(width: 420, height: 520)
    }

    private var belt: BeltRank { beltRank ?? .white }

    var body: some View {
        // 동작 줄이기면 도는 것이 없어 자주 그릴 까닭이 없다 — 고른 카드로 옮겨 서는 것만 보이면 된다
        // 평소엔 화면 주사율을 그대로 따른다 — 1/60로 묶으면 120Hz 화면에서 스크롤보다 덜 부드럽고,
        // 화면 틱이 1/60보다 살짝 짧게 오면 그 프레임을 건너뛰어 간격이 고르지 않다(넘길 때 버벅임).
        // 멈춰 세운 카드처럼 움직일 것이 없으면 쉰다(model.isResting).
        TimelineView(.animation(minimumInterval: reduceMotion ? 0.25 : nil, paused: !isVisible || model.isResting)) { context in
            let frame = model.step(now: context.date.timeIntervalSinceReferenceDate, reduceMotion: reduceMotion)
            ZStack {
                glow(opacity: frame.glow)

                // 화면 밖으로 빠진 카드(두 칸 넘게 떨어진 카드)도 투명하게 두기만 한다(그리진 않는다).
                // 보일 때 새로 만들면 넘기는 도중에 카드 전체를 만들고 그림을 풀어 그 프레임이 멈칫한다. 카드는 많아야 넷이다.
                ForEach(styles.indices, id: \.self) { index in
                    slot(index, frame: frame.slots[index])
                        .zIndex(frame.slots[index].zIndex)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: StyleCardMetrics.size.height)
        .contentShape(Rectangle())
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { stageWidth = $0 }
        // 아래위로 미는 건 스크롤에 넘긴다(시안 touch-action: pan-y)
        .simultaneousGesture(dragGesture)
        .onChange(of: isTouching) { _, touching in
            // 손을 빼앗긴 경우 — 손으로 돌리던 카드가 어중간한 각도로 멈춰 서지 않게 놓은 것으로 친다
            // 보통 손을 떼면 onEnded가 먼저 손을 정리한다. 순서가 뒤바뀌어도 튕긴 힘을 잃지 않게 한 차례 뒤에 본다.
            if !touching {
                Task { @MainActor in model.pointerCancelled(now: Date.now.timeIntervalSinceReferenceDate) }
            }
        }
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
        .onChange(of: selectedIndex) { _, newValue in
            model.go(to: newValue, now: Date.now.timeIntervalSinceReferenceDate, reduceMotion: reduceMotion)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint("위아래로 쓸어 다른 카드를 골라요")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: requestSelect(selectedIndex + 1)
            case .decrement: requestSelect(selectedIndex - 1)
            @unknown default: break
            }
        }
        .accessibilityAction(named: "카드 뒤집기") {
            model.flip(now: Date.now.timeIntervalSinceReferenceDate, reduceMotion: reduceMotion)
        }
    }

    // MARK: - Slot

    private func slot(_ index: Int, frame: VelvetStageModel.SlotFrame) -> some View {
        let style = styles[index]
        let space = VelvetSpace(
            rotation: frame.rotation,
            slot: frame.pose,
            perspective: Metrics.perspective,
            originY: Metrics.perspectiveOriginY
        )

        return ZStack {
            // 바닥 그림자 — 카드가 옆으로 설수록 좁아진다
            Ellipse()
                .fill(RadialGradient(colors: [Color.black.opacity(0.6), .clear], center: .center, startRadius: 0, endRadius: Metrics.floorSize.width / 2))
                .scaleEffect(x: 1, y: Metrics.floorSize.height / Metrics.floorSize.width)
                .frame(width: Metrics.floorSize.width, height: Metrics.floorSize.height)
                .projectionEffect(space.projection(
                    size: Metrics.floorSize,
                    offset: [0, Metrics.floorOffsetY, Metrics.floorDepth],
                    inCard: false,
                    scaleX: frame.floorScale
                ))

            VelvetCard3D(
                size: StyleCardMetrics.size,
                cornerRadius: StyleCardMetrics.cornerRadius,
                thickness: StyleCardMetrics.thickness,
                edge: belt.velvet.edge,
                space: space,
                veil: frame.veil,
                // 조명(빛 결 · 테두리 번짐)은 가운데 카드만 — 옆 카드는 흐리게 덮여 차이가 안 보이고 매 프레임 그리는 일만 는다.
                // 넘기는 동안엔 거리에 따라 서서히 바뀐다(model.step).
                lighting: frame.lighting
            ) {
                VelvetCardFront(style: style, belt: belt)
            } back: {
                VelvetCardBack(category: category, style: style, belt: belt)
            }
        }
        .frame(width: StyleCardMetrics.size.width, height: StyleCardMetrics.size.height)
        .opacity(frame.opacity)
    }

    /// 카드 뒤에서 띠 색으로 번지는 빛. 카드를 고르면 잠깐 번쩍인다.
    private func glow(opacity: Double) -> some View {
        Ellipse()
            .fill(EllipticalGradient(colors: [belt.velvet.glow.opacity(0.4), belt.velvet.glow.opacity(0)]))
            .frame(width: Metrics.glowSize.width, height: Metrics.glowSize.height)
            // 빛 자체는 그대로고 밝기만 바뀐다. 한 번 GPU로 그린 판의 투명도만 바꿔, 밝기가 바뀔 때마다 큰 그라데이션을 CPU로 다시 칠하지 않게 한다.
            .drawingGroup()
            .opacity(opacity)
            .allowsHitTesting(false)
    }

    // MARK: - Gesture

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isTouching) { _, state, _ in state = true }
            .onChanged { value in
                model.pointerChanged(
                    start: value.startLocation,
                    location: value.location,
                    translation: value.translation,
                    centerX: stageWidth / 2,
                    cardHalfWidth: StyleCardMetrics.size.width / 2,
                    now: Date.now.timeIntervalSinceReferenceDate
                )
            }
            .onEnded { value in
                let request = model.pointerEnded(
                    translation: value.translation,
                    velocityX: value.velocity.width,
                    now: Date.now.timeIntervalSinceReferenceDate,
                    reduceMotion: reduceMotion
                )
                if let request { requestSelect(request) }
            }
    }

    private func requestSelect(_ index: Int) {
        guard !styles.isEmpty else { return }
        let clamped = min(max(0, index), styles.count - 1)
        guard clamped != selectedIndex else { return }
        onSelect(clamped)
    }

    private var accessibilityLabel: String {
        guard styles.indices.contains(selectedIndex) else { return category }
        let style = styles[selectedIndex]
        let title = style.fullTitle.replacingOccurrences(of: "\n", with: " ")
        return "최애 \(category), \(title). \(style.cardDescription)"
    }
}

// MARK: - Model

/// 무대의 움직임 상태. 매 프레임 `step`으로 한 칸씩 민다.
/// 화면을 다시 그리지 않게 움직임 값은 관찰하지 않고, 쉬는지(`isResting`)만 화면이 본다.
@MainActor
@Observable
final class VelvetStageModel {
    struct SlotFrame {
        var rotation: Double = 0
        var pose = VelvetSlotPose()
        var opacity: Double = 1
        var zIndex: Double = 0
        var veil: Double = 0
        var floorScale: CGFloat = 1
        var lighting: Double = 1
    }

    struct Frame {
        var slots: [SlotFrame]
        var glow: Double
    }

    private struct SpinTo {
        var from: Double
        var to: Double
        var start: TimeInterval
        var duration: TimeInterval
    }

    private struct Slot {
        var rotation: Double = 0
        /// 도는 빠르기(도/초). 손으로 튕기면 크게 시작해 `spinSpeed`까지 줄어든다.
        var speed: Double = 0
        /// 저절로 도는 방향(1 · -1) — 마지막으로 튕긴 쪽을 따른다
        var direction: Double = 1
        var spins = false
        var lift: Double = 0
        var spinTo: SpinTo?
    }

    /// 누르기 시작한 손
    private struct Pointer {
        var index: Int
        var start: CGPoint
        var lastX: CGFloat
        var isCenter: Bool
        var wasSpinning: Bool
        /// 가운데 카드를 옆으로 끌어 손으로 돌리는 중
        var isRotating = false
        /// 위아래로 밀어 스크롤하는 손 — 누르기 · 넘기기로 보지 않는다
        var isScrolling = false
    }

    private enum Metrics {
        /// 18초에 한 바퀴 — 그림을 읽을 수 있을 만큼 느리게
        static let spinSpeed: Double = 20
        /// 멈춘 카드가 저절로 도는 빠르기까지 붙는 비율(1초에)
        static let spinUpRate: Double = 0.8
        /// 튕긴 카드가 느려지는 비율(1초에) — 3이면 1초 뒤 힘의 약 5%가 남는다
        static let flingFriction: Double = 3
        /// 튕겨서 낼 수 있는 가장 빠른 빠르기(도/초)
        static let maxFlingSpeed: Double = 1440
        /// 이보다 느리게 놓으면 튕긴 게 아니라 놓은 것으로 본다(방향을 바꾸지 않는다)
        static let flingThreshold: Double = 60
        static let introDuration: TimeInterval = 1.6
        static let introTurns: Double = 720
        static let selectSpinDuration: TimeInterval = 0.95
        static let settleDuration: TimeInterval = 0.5
        static let slotSpacing: CGFloat = 292
        static let sideDepth: CGFloat = 210
        static let sideTilt: Double = 32
        static let springStiffness: Double = 110
        static let springDamping: Double = 0.72
        /// 손가락 1pt에 도는 각도 — 카드 폭(250)을 끌면 반 바퀴 조금 넘게
        static let dragSensitivity: Double = 0.75
        static let tapSlop: CGFloat = 6
        static let swipeDistance: CGFloat = 30
        static let glowRest: Double = 0.45
        static let glowFlash: Double = 0.85
        static let flashDuration: TimeInterval = 0.12
        /// 이보다 덜 가까우면 조명을 그리지 않는다(세기 약 0.1% — 눈에 안 보인다)
        static let lightingCutoff: Double = 0.02
    }

    /// 움직일 것이 없어 다시 그리기를 쉬는 중. 화면은 이 값만 본다.
    private(set) var isResting = false

    @ObservationIgnored private var slots: [Slot]
    @ObservationIgnored private var current: Double
    @ObservationIgnored private var velocity: Double = 0
    @ObservationIgnored private var target: Int
    private let entrance: VelvetCardStage.Entrance
    @ObservationIgnored private var introStart: TimeInterval?
    @ObservationIgnored private var lastTime: TimeInterval?
    @ObservationIgnored private var isDragging = false
    @ObservationIgnored private var pointer: Pointer?
    @ObservationIgnored private var flashUntil: TimeInterval = 0
    @ObservationIgnored private var glow = Metrics.glowRest
    /// 쉬기로 바꾸려고 걸어 둔 일 — 그리는 도중엔 관찰 값을 바꾸지 않고 다음 차례에 바꾼다
    @ObservationIgnored private var restTask: Task<Void, Never>?

    init(count: Int, selected: Int, entrance: VelvetCardStage.Entrance) {
        slots = Array(repeating: Slot(), count: count)
        current = Double(selected)
        target = selected
        self.entrance = entrance
        if slots.indices.contains(selected) { slots[selected].spins = true }
    }

    // MARK: Frame

    func step(now: TimeInterval, reduceMotion: Bool) -> Frame {
        if introStart == nil { begin(now: now, reduceMotion: reduceMotion) }
        let delta = min(0.05, max(0, now - (lastTime ?? now)))
        lastTime = now

        // 고르기 — 살짝 넘쳤다가 자리 잡는 스프링
        if reduceMotion {
            current = Double(target)
            velocity = 0
        } else {
            let stiffness = Metrics.springStiffness
            let damping = 2 * stiffness.squareRoot() * Metrics.springDamping
            velocity += (-stiffness * (current - Double(target)) - damping * velocity) * delta
            current += velocity * delta
        }

        let introProgress = reduceMotion ? 1 : min(1, (now - (introStart ?? now)) / Metrics.introDuration)
        let introEase = Self.ease(introProgress)

        var frames: [SlotFrame] = []
        for index in slots.indices {
            var slot = slots[index]
            let distance = Double(index) - current
            let absDistance = abs(distance)
            let isCenter = index == target

            if let spin = slot.spinTo {
                let progress = min(1, (now - spin.start) / spin.duration)
                slot.rotation = spin.from + (spin.to - spin.from) * Self.ease(progress)
                if progress >= 1 {
                    slot.rotation = spin.to
                    slot.spinTo = nil
                }
            } else if isCenter && slot.spins && !isDragging && !reduceMotion {
                let cruise = Metrics.spinSpeed * slot.direction
                // 튕긴 힘이 남았으면 마찰로 줄이고, 멈춰 있었으면 천천히 붙는다
                let rate = abs(slot.speed) > Metrics.spinSpeed ? Metrics.flingFriction : Metrics.spinUpRate
                slot.speed += (cruise - slot.speed) * min(1, delta * rate)
                slot.rotation += slot.speed * delta
            } else if !isCenter {
                // 옆 카드는 가장 가까운 앞면으로 돌아와 선다
                let face = (slot.rotation / 360).rounded() * 360
                slot.rotation += (face - slot.rotation) * min(1, delta * 6)
            }

            var rotation = slot.rotation
            var scale: CGFloat = 1
            var y: CGFloat = 0
            var opacity: Double = 1
            var spread: CGFloat = 1
            if introProgress < 1 {
                if isCenter {
                    if entrance == .intro {
                        rotation = slot.rotation - Metrics.introTurns * (1 - introEase)
                        scale = 0.35 + 0.65 * introEase
                        y = 160 * (1 - introEase)
                        opacity = min(1, introProgress * 3)
                    }
                } else {
                    spread = 1 + 1.4 * (1 - Self.ease(max(0, (introProgress - 0.25) / 0.75)))
                    opacity = min(1, max(0, (introProgress - 0.25) * 2))
                }
            }

            let lift = slot.lift
            var frame = SlotFrame()
            frame.rotation = rotation
            frame.pose = VelvetSlotPose(
                x: distance * Metrics.slotSpacing * spread,
                y: y - lift * 10,
                z: -min(absDistance, 2) * Metrics.sideDepth + lift * 40,
                tilt: -max(-1.3, min(1.3, distance)) * Metrics.sideTilt,
                scale: scale * (1 + lift * 0.05)
            )
            frame.opacity = opacity * (absDistance > 1.9 ? max(0, 1 - (absDistance - 1.9) * 3) : 1)
            frame.zIndex = 10 - (absDistance * 2).rounded()
            frame.veil = min(1, absDistance) * 0.38
            frame.lighting = Self.lighting(distance: absDistance)
            let light = VelvetLighting(angle: rotation)
            frame.floorScale = 0.35 + 0.65 * abs(light.cosine)
            frames.append(frame)

            slot.lift += ((isCenter && slot.spinTo != nil ? 1 : 0) - slot.lift) * min(1, delta * 7)
            slots[index] = slot
        }

        // 뒤쪽 빛 — 번쩍일 땐 빨리 켜지고 천천히 가라앉는다
        let glowTarget = now < flashUntil ? Metrics.glowFlash : Metrics.glowRest
        glow += (glowTarget - glow) * min(1, delta * (glowTarget > glow ? 25 : 6))

        updateResting(now: now, introProgress: introProgress, glowTarget: glowTarget, reduceMotion: reduceMotion)
        return Frame(slots: frames, glow: glow)
    }

    /// 다가가기만 하는 값들(스프링 · 옆 카드 면 · 떠오름 · 빛)이 거의 닿았으면 딱 맞추고 쉰다.
    /// 그대로 두면 눈에 안 보일 만큼 조금씩 계속 바뀌어 멈춘 화면도 매 프레임 다시 그린다.
    private func updateResting(now: TimeInterval, introProgress: Double, glowTarget: Double, reduceMotion: Bool) {
        let settled = introProgress >= 1
            && pointer == nil
            && now >= flashUntil
            && abs(current - Double(target)) < 0.001 && abs(velocity) < 0.01
            && abs(glow - glowTarget) < 0.002
            && slots.indices.allSatisfy { index in
                let slot = slots[index]
                let face = (slot.rotation / 360).rounded() * 360
                return slot.spinTo == nil
                    && slot.lift < 0.002
                    // 동작 줄이기면 가운데 카드도 돌지 않는다
                    && !(index == target && slot.spins && !reduceMotion)
                    && (index == target || abs(face - slot.rotation) < 0.05)
            }
        guard settled else { return }
        current = Double(target)
        velocity = 0
        glow = glowTarget
        for index in slots.indices {
            slots[index].lift = 0
            if index != target { slots[index].rotation = (slots[index].rotation / 360).rounded() * 360 }
        }
        guard !isResting, restTask == nil else { return }
        // 그리는 도중에 관찰 값을 바꾸면 안 되니 다음 차례에 쉰다
        restTask = Task { @MainActor [weak self] in
            guard let self, !Task.isCancelled else { return }
            restTask = nil
            isResting = true
        }
    }

    /// 손 · 고르기 · 뒤집기처럼 움직일 일이 생기면 다시 그리기 시작한다
    private func wake() {
        restTask?.cancel()
        restTask = nil
        guard isResting else { return }
        isResting = false
        // 쉬는 동안 흐른 시간을 한 번에 몰아 움직이지 않게 처음부터 잰다.
        // 움직이는 중엔 그대로 둔다 — 손이 움직일 때마다 지우면 옆 카드 · 스프링이 멈칫한다.
        lastTime = nil
    }

    private func begin(now: TimeInterval, reduceMotion: Bool) {
        introStart = now
        guard entrance == .select, slots.indices.contains(target) else { return }
        spinUp(target, now: now, reduceMotion: reduceMotion)
    }

    // MARK: Select

    /// 그 카드를 가운데로 — 한 바퀴 돌며 떠오르고 뒤쪽 빛이 번쩍인다
    func go(to index: Int, now: TimeInterval, reduceMotion: Bool) {
        guard slots.indices.contains(index), index != target else { return }
        wake()
        slots[target].spins = false
        slots[target].spinTo = nil
        target = index
        spinUp(index, now: now, reduceMotion: reduceMotion)
    }

    private func spinUp(_ index: Int, now: TimeInterval, reduceMotion: Bool) {
        slots[index].spins = true
        slots[index].speed = 0
        let rotation = slots[index].rotation
        slots[index].spinTo = SpinTo(
            from: rotation - 360,
            to: rotation,
            start: now,
            duration: reduceMotion ? 0.001 : Metrics.selectSpinDuration
        )
        flashUntil = now + Metrics.flashDuration
    }

    /// 가운데 카드를 멈추고 반대 면으로 돌린다(VoiceOver '카드 뒤집기')
    func flip(now: TimeInterval, reduceMotion: Bool) {
        guard slots.indices.contains(target) else { return }
        wake()
        var slot = slots[target]
        slot.spins = false
        slot.speed = 0
        let face = (slot.rotation / 180).rounded() * 180 + 180
        slot.spinTo = SpinTo(from: slot.rotation, to: face, start: now, duration: reduceMotion ? 0.001 : Metrics.settleDuration)
        slots[target] = slot
    }

    // MARK: Pointer

    func pointerChanged(
        start: CGPoint,
        location: CGPoint,
        translation: CGSize,
        centerX: CGFloat,
        cardHalfWidth: CGFloat,
        now: TimeInterval
    ) {
        wake()
        // 새 손이면(앞 손이 스크롤에 빼앗겨 끝나지 않았어도) 처음부터 잰다
        if pointer?.start != start {
            isDragging = false
            let offset = start.x - centerX
            let index: Int
            if abs(offset) <= cardHalfWidth {
                index = target
            } else {
                let side = offset < 0 ? target - 1 : target + 1
                index = slots.indices.contains(side) ? side : -1
            }
            let isCenter = index == target
            pointer = Pointer(
                index: index,
                start: start,
                lastX: start.x,
                isCenter: isCenter,
                wasSpinning: isCenter && slots.indices.contains(target) && slots[target].spins
            )
        }
        guard var pointer else { return }
        let horizontal = abs(translation.width)
        let vertical = abs(translation.height)

        if !pointer.isRotating && !pointer.isScrolling {
            if vertical > Metrics.tapSlop && vertical >= horizontal {
                pointer.isScrolling = true
            } else if pointer.isCenter && horizontal > Metrics.tapSlop, slots.indices.contains(pointer.index) {
                // 옆으로 끌기 시작했을 때만 손으로 잡는다 — 그 전까지는 돌던 동작을 그대로 둔다
                pointer.isRotating = true
                pointer.lastX = location.x
                isDragging = true
                slots[pointer.index].spinTo = nil
                slots[pointer.index].spins = false
                slots[pointer.index].speed = 0
            }
        }
        if pointer.isRotating, slots.indices.contains(pointer.index) {
            slots[pointer.index].rotation += Double(location.x - pointer.lastX) * Metrics.dragSensitivity
            pointer.lastX = location.x
        }
        self.pointer = pointer
    }

    /// 손을 스크롤에 빼앗겨 `onEnded` 없이 끝났을 때 — 돌리던 카드는 힘 없이 놓은 것으로 친다
    func pointerCancelled(now: TimeInterval) {
        guard let pointer else { return }
        self.pointer = nil
        isDragging = false
        guard pointer.isRotating, slots.indices.contains(pointer.index) else { return }
        slots[pointer.index].spins = true
        slots[pointer.index].speed = 0
    }

    /// 손을 뗐을 때. 다른 카드를 골라야 하면 그 번호를 돌려준다(실제로 옮기는 건 `go`).
    func pointerEnded(translation: CGSize, velocityX: CGFloat, now: TimeInterval, reduceMotion: Bool) -> Int? {
        guard let pointer else { return nil }
        self.pointer = nil
        isDragging = false
        guard !pointer.isScrolling else { return nil }

        let isTap = (translation.width * translation.width + translation.height * translation.height).squareRoot() <= Metrics.tapSlop
        if pointer.isCenter {
            guard slots.indices.contains(pointer.index) else { return nil }
            var slot = slots[pointer.index]
            if pointer.isRotating && !reduceMotion {
                // 놓은 손의 빠르기를 그대로 이어받아 더 돌다가, 마찰로 줄어 저절로 도는 빠르기가 된다
                let fling = Double(velocityX) * Metrics.dragSensitivity
                slot.speed = min(max(fling, -Metrics.maxFlingSpeed), Metrics.maxFlingSpeed)
                if abs(fling) > Metrics.flingThreshold { slot.direction = fling < 0 ? -1 : 1 }
                slot.spins = true
            } else if pointer.isRotating || (isTap && pointer.wasSpinning) {
                // 멈추고 가까운 면(앞 · 뒤)으로 돌아온다
                slot.spins = false
                slot.speed = 0
                let face = (slot.rotation / 180).rounded() * 180
                slot.spinTo = SpinTo(from: slot.rotation, to: face, start: now, duration: reduceMotion ? 0.001 : Metrics.settleDuration)
            } else if isTap {
                slot.spins = true
                slot.speed = 0
            }
            slots[pointer.index] = slot
            return nil
        }
        // 들어오는 동안엔 옆 카드가 아직 안 보여 고르지 않는다
        if let introStart, !reduceMotion, now - introStart < Metrics.introDuration { return nil }
        if abs(translation.width) > Metrics.swipeDistance {
            return target + (translation.width < 0 ? 1 : -1)
        }
        return isTap && pointer.index >= 0 ? pointer.index : nil
    }

    private static func ease(_ progress: Double) -> Double {
        1 - pow(1 - progress, 3)
    }

    /// 가운데에서 떨어진 거리에 따른 조명 세기. 반 칸에서 한꺼번에 켜고 끄면 넘기는 한가운데서 밝기가 툭 바뀌고
    /// 그 프레임에 조명 그리기가 몰려 버벅여 보여, 한 칸 사이에서 서서히 바꾼다.
    /// 가운데 카드가 도는 동안엔 스프링이 끝없이 가까워지기만 해 옆 카드가 딱 한 칸에 서지 않으므로,
    /// 거의 다 왔으면 0으로 끊어 옆 카드에 안 보이는 조명이 남아 매 프레임 그리지 않게 한다.
    private static func lighting(distance: Double) -> Double {
        let closeness = 1 - min(1, distance)
        guard closeness > Metrics.lightingCutoff else { return 0 }
        return closeness * closeness * (3 - 2 * closeness)
    }
}

// MARK: - Background

/// 무대 뒤 — 띠 색 홀로그램 바탕이 천천히 흐르고, 왼쪽 위에서 조명이 비춘다
struct VelvetStageBackground: View {
    let beltRank: BeltRank?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drifting = false

    private static let holo = Gradient(colors: [
        Color(hex: "#FF7AD9").opacity(0.10), Color(hex: "#7AD7FF").opacity(0.08),
        Color(hex: "#B8FF9A").opacity(0.06), Color(hex: "#FFD27A").opacity(0.09),
        Color(hex: "#C08BFF").opacity(0.11), Color(hex: "#FF7AD9").opacity(0.10)
    ])

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                Color(hex: "#140A22")

                (beltRank ?? .white).velvet.stage.swiftUIImage
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width * 1.12, height: size.height * 1.12)
                    // 크기 · 자리(레이아웃)는 움직이지 않고 확대 · 이동만 흐르게 한다
                    .animation(drifting ? .easeInOut(duration: 22).repeatForever(autoreverses: true) : nil) { content in
                        content
                            .scaleEffect(drifting ? 1.12 : 1.04)
                            .offset(
                                x: size.width * 1.12 * (drifting ? 0.02 : -0.015),
                                y: size.height * 1.12 * (drifting ? -0.02 : 0.01)
                            )
                    }
                    .frame(width: size.width, height: size.height)

                AngularGradient(gradient: Self.holo, center: .center)
                    .frame(width: 1000, height: 1000)
                    .animation(drifting ? .linear(duration: 40).repeatForever(autoreverses: false) : nil) { content in
                        content.rotationEffect(.degrees(drifting ? 360 : 0))
                    }
                    .frame(width: size.width, height: size.height)

                lamp(size)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { drifting = !reduceMotion }
        .onDisappear { drifting = false }
        .onChange(of: reduceMotion) { _, reduce in drifting = !reduce }
    }

    /// 왼쪽 위 조명과 아래쪽 그늘
    private func lamp(_ size: CGSize) -> some View {
        let radiusX = size.width * 0.6
        let radiusY = size.height * 0.45
        return ZStack {
            RadialGradient(
                stops: [.init(color: .white.opacity(0.18), location: 0), .init(color: .white.opacity(0), location: 0.7)],
                center: .center,
                startRadius: 0,
                endRadius: radiusX
            )
            .frame(width: radiusX * 2, height: radiusX * 2)
            .scaleEffect(x: 1, y: radiusY / radiusX)
            .position(x: size.width * 0.12, y: size.height * 0.08)

            LinearGradient(
                stops: [.init(color: .black.opacity(0), location: 0.7), .init(color: .black.opacity(0.44), location: 1)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(width: size.width, height: size.height)
    }
}
