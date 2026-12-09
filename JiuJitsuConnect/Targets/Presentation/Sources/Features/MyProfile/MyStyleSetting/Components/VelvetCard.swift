//
//  VelvetCard.swift
//  Presentation
//
//  벨벳 띠 캐릭터 기술 카드(#531) — 앞뒤 두 면 · 띠 색 두께 · 왼쪽 위 조명.
//  시안: design/tech-card/kit/35-카드-회전화면/proto/index.html (빛 계산 값은 거기서 그대로 옮겼다)
//

// 시안의 빛 · 원근 계산식(r · s · c · m …)을 그대로 옮겨, 식과 대조하기 쉽게 짧은 이름을 쓴다.
// swiftlint:disable identifier_name large_tuple

import SwiftUI
import QuartzCore
import DesignSystem
import CoreKit
import Domain

/// 고르기 화면 큰 카드(앞면 · 뒷면 · 빈 카드)가 함께 쓰는 크기
enum StyleCardMetrics {
    static let size = CGSize(width: 250, height: 450)
    static let cornerRadius: CGFloat = 38
    /// 앞뒤 면 사이 두께. 옆으로 설 때 띠 색으로 보인다.
    static let thickness: CGFloat = 4.6
}

// MARK: - 띠 색

/// 띠마다 다른 카드 두께 색 · 무대 빛 색 · 무대 바탕
struct VelvetBeltPalette {
    let edge: VelvetRGB
    let glow: Color
    let stage: ImageAsset
}

/// 두께 색을 조명에 따라 섞으려고 RGB 값으로 들고 있는다
struct VelvetRGB {
    let r: Double
    let g: Double
    let b: Double

    init(_ hex: UInt32) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
    }

    private init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    func mixed(with other: VelvetRGB, _ amount: Double) -> VelvetRGB {
        let t = min(1, max(0, amount))
        return VelvetRGB(r: r + (other.r - r) * t, g: g + (other.g - g) * t, b: b + (other.b - b) * t)
    }

    var color: Color { Color(red: r, green: g, blue: b) }

    static let black = VelvetRGB(0x000000)
    static let white = VelvetRGB(0xFFFFFF)
}

extension BeltRank {
    /// 띠 순서(흰 · 파랑 · 보라 · 갈색 · 검정)대로 하나를 고른다
    func pick<T>(_ white: T, _ blue: T, _ purple: T, _ brown: T, _ black: T) -> T {
        switch self {
        case .white: return white
        case .blue: return blue
        case .purple: return purple
        case .brown: return brown
        case .black: return black
        }
    }

    /// 검은띠는 두께 · 빛이 빨강이다(머리띠 색)
    var velvet: VelvetBeltPalette {
        let stage = Assets.MyProfile.VelvetStage.self
        return pick(
            VelvetBeltPalette(edge: VelvetRGB(0xE4E6EE), glow: Color(hex: "#D9E2FF"), stage: stage.white),
            VelvetBeltPalette(edge: VelvetRGB(0x2F6BFF), glow: Color(hex: "#4A86FF"), stage: stage.blue),
            VelvetBeltPalette(edge: VelvetRGB(0x8A4DFF), glow: Color(hex: "#B07BFF"), stage: stage.purple),
            VelvetBeltPalette(edge: VelvetRGB(0xA5602F), glow: Color(hex: "#E09A5C"), stage: stage.brown),
            VelvetBeltPalette(edge: VelvetRGB(0xD7192E), glow: Color(hex: "#FF3B4E"), stage: stage.black)
        )
    }
}

// MARK: - 기술 그림

/// 띠 캐릭터가 기술을 거는 벨벳 그림 9장면
enum VelvetPose {
    case top, guardPosition, escape, armLock, legLock, guardPass, choke, sweep, takedown

    init?(style: any StyleSelectable) {
        switch style {
        case let position as PositionType:
            switch position {
            case .top: self = .top
            case .guard: self = .guardPosition
            }
        case let submission as SubmissionType:
            switch submission {
            case .armLocks: self = .armLock
            case .legLocks: self = .legLock
            case .chokes: self = .choke
            }
        case let technique as TechniqueType:
            switch technique {
            case .escapes: self = .escape
            case .guardPasses: self = .guardPass
            case .sweeps: self = .sweep
            case .takedowns: self = .takedown
            }
        default:
            return nil
        }
    }

    func image(for belt: BeltRank) -> ImageAsset {
        typealias Art = Assets.MyProfile.VelvetCard
        switch self {
        case .top: return belt.pick(Art.whiteTop, Art.blueTop, Art.purpleTop, Art.brownTop, Art.blackTop)
        case .guardPosition: return belt.pick(Art.whiteGuard, Art.blueGuard, Art.purpleGuard, Art.brownGuard, Art.blackGuard)
        case .escape: return belt.pick(Art.whiteEscape, Art.blueEscape, Art.purpleEscape, Art.brownEscape, Art.blackEscape)
        case .armLock: return belt.pick(Art.whiteArmLock, Art.blueArmLock, Art.purpleArmLock, Art.brownArmLock, Art.blackArmLock)
        case .legLock: return belt.pick(Art.whiteLegLock, Art.blueLegLock, Art.purpleLegLock, Art.brownLegLock, Art.blackLegLock)
        case .guardPass: return belt.pick(Art.whiteGuardPass, Art.blueGuardPass, Art.purpleGuardPass, Art.brownGuardPass, Art.blackGuardPass)
        case .choke: return belt.pick(Art.whiteChoke, Art.blueChoke, Art.purpleChoke, Art.brownChoke, Art.blackChoke)
        case .sweep: return belt.pick(Art.whiteSweep, Art.blueSweep, Art.purpleSweep, Art.brownSweep, Art.blackSweep)
        case .takedown: return belt.pick(Art.whiteTakedown, Art.blueTakedown, Art.purpleTakedown, Art.brownTakedown, Art.blackTakedown)
        }
    }

    /// MY 칸처럼 작게(폭 약 120pt 이하) 보이는 자리에 쓰는 360px 그림 — 큰 그림(720px)을 풀면 장당 약 2MB, 이건 약 0.5MB
    func smallImage(for belt: BeltRank) -> ImageAsset {
        typealias Art = Assets.MyProfile.VelvetCardSmall
        switch self {
        case .top: return belt.pick(Art.whiteTop, Art.blueTop, Art.purpleTop, Art.brownTop, Art.blackTop)
        case .guardPosition: return belt.pick(Art.whiteGuard, Art.blueGuard, Art.purpleGuard, Art.brownGuard, Art.blackGuard)
        case .escape: return belt.pick(Art.whiteEscape, Art.blueEscape, Art.purpleEscape, Art.brownEscape, Art.blackEscape)
        case .armLock: return belt.pick(Art.whiteArmLock, Art.blueArmLock, Art.purpleArmLock, Art.brownArmLock, Art.blackArmLock)
        case .legLock: return belt.pick(Art.whiteLegLock, Art.blueLegLock, Art.purpleLegLock, Art.brownLegLock, Art.blackLegLock)
        case .guardPass: return belt.pick(Art.whiteGuardPass, Art.blueGuardPass, Art.purpleGuardPass, Art.brownGuardPass, Art.blackGuardPass)
        case .choke: return belt.pick(Art.whiteChoke, Art.blueChoke, Art.purpleChoke, Art.brownChoke, Art.blackChoke)
        case .sweep: return belt.pick(Art.whiteSweep, Art.blueSweep, Art.purpleSweep, Art.brownSweep, Art.blackSweep)
        case .takedown: return belt.pick(Art.whiteTakedown, Art.blueTakedown, Art.purpleTakedown, Art.brownTakedown, Art.blackTakedown)
        }
    }

    /// 그림 속 캐릭터 덩어리 범위(그림 폭 · 높이에 견준 왼 · 위 · 오른 · 아래). 뒷면에서 이 가운데를 카드 가운데에 맞춘다.
    var characterBox: (minX: CGFloat, minY: CGFloat, maxX: CGFloat, maxY: CGFloat) {
        switch self {
        case .takedown: return (0.151, 0.306, 0.849, 0.849)
        case .guardPosition, .top: return (0.045, 0.276, 0.955, 0.724)
        case .guardPass: return (0.106, 0.238, 0.898, 0.823)
        case .sweep: return (0.151, 0.239, 0.849, 0.849)
        case .choke: return (0.137, 0.302, 0.861, 0.811)
        case .armLock: return (0.074, 0.252, 0.826, 0.968)
        case .legLock: return (0.127, 0.292, 0.907, 0.855)
        case .escape: return (0.068, 0.244, 0.918, 0.789)
        }
    }
}

extension StyleSelectable {
    /// 그 띠를 맨 캐릭터가 이 기술을 거는 벨벳 그림(바탕 포함). 모르는 스타일이면 아이콘.
    func velvetArt(belt: BeltRank) -> ImageAsset {
        VelvetPose(style: self)?.image(for: belt) ?? iconImage
    }

    /// 같은 그림의 작은 판(360px) — MY · 남의 프로필 최애 기술 칸
    func velvetArtSmall(belt: BeltRank) -> ImageAsset {
        VelvetPose(style: self)?.smallImage(for: belt) ?? iconImage
    }
}

// MARK: - 조명

/// 왼쪽 위 앞에서 비추는 조명 하나를 받은 카드의 밝기 · 반사 값. 시안 `light()` 그대로.
struct VelvetLighting {
    /// 각도의 cos · sin
    let cosine: Double
    let sine: Double
    /// 면 그늘(먹색 덮개 투명도)
    let shade: Double
    /// 면을 지나가는 반사 띠 자리(%)와 세기
    let specPosition: Double
    let specOpacity: Double
    /// 비스듬할 때 빛 쪽 모서리에서 번지는 하얀 반사
    let fresnel: Double
    let fresnelFromLeading: Bool
    /// 무지개 결 자리(%)
    let holoPosition: Double
    /// 두께(옆면) 밝기 · 반짝임
    let edgeLight: Double
    let edgeShine: Double
    /// 둥근 테두리 위 빛 호의 자리(conic 각도, 위가 0)와 세기
    let rimAngle: Double
    let rimOpacity: Double

    private static let light: SIMD3<Double> = [-0.55, 0.35, 0.76]
    private static let half: SIMD3<Double> = [-0.293, 0.186, 0.938]

    /// 시안은 위아래 성분을 빼고 잰다
    private static func flatDot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double {
        a.x * b.x + a.z * b.z
    }

    init(angle: Double) {
        let r = angle * .pi / 180
        let s = sin(r)
        let c = cos(r)
        cosine = c
        sine = s

        let face: SIMD3<Double> = c >= 0 ? [s, 0, c] : [-s, 0, -c]
        let diffuse = max(0, Self.flatDot(face, Self.light)) / 0.94
        let faceHalf = max(0, Self.flatDot(face, Self.half))
        shade = (1 - diffuse) * 0.3
        specPosition = 50 - 150 * sin(r + 0.62)
        specOpacity = 0.15 + 0.85 * pow(faceHalf, 10)
        fresnel = pow(1 - abs(c), 3) * 0.55
        fresnelFromLeading = !(s * c < 0)
        holoPosition = (angle * 0.9).truncatingRemainder(dividingBy: 300)

        // 보이는 옆면(두께)
        let side: SIMD3<Double> = s < 0 ? [c, 0, -s] : [-c, 0, s]
        let lit = max(0, Self.flatDot(side, Self.light))
        let sideHalf = max(0, Self.flatDot(side, Self.half))
        edgeLight = 0.25 + 0.75 * lit
        edgeShine = pow(sideHalf, 14) * min(1, abs(s) * 2)

        // 둥근 테두리에서 빛을 가장 세게 받는 자리
        let axis: SIMD3<Double> = c >= 0 ? [c, 0, -s] : [-c, 0, s]
        var best = 0.0
        var bestPhi = 0.0
        for k in 0..<72 {
            let phi = Double(k * 5) * .pi / 180
            let n: SIMD3<Double> = [face.x + cos(phi) * axis.x, sin(phi), face.z + cos(phi) * axis.z]
            let length = (n * n).sum().squareRoot()
            let v = (n * Self.half).sum() / length
            if v > best {
                best = v
                bestPhi = Double(k * 5)
            }
        }
        rimAngle = 90 - bestPhi
        rimOpacity = min(1, 0.1 + 1.25 * pow(best, 14))
    }

    /// 조명에 따라 어둡게 · 하얗게 섞은 두께 색
    func edgeColor(_ belt: VelvetRGB) -> Color {
        belt.mixed(with: .black, (1 - edgeLight) * 0.5)
            .mixed(with: .white, edgeShine * 0.45)
            .color
    }
}

// MARK: - 3D 자리

/// 카드가 놓인 자리 — 시안 `.slot` 의 translate3d · rotateY · scale
struct VelvetSlotPose {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var z: CGFloat = 0
    /// 세로축 기울기(도)
    var tilt: Double = 0
    var scale: CGFloat = 1
}

/// 납작한 층(면 · 두께 한 겹 · 바닥 그림자)을 3D 자리로 그리는 원근 변환
struct VelvetSpace {
    /// 카드 자체의 세로축 회전(도). 0 = 앞면.
    var rotation: Double
    var slot = VelvetSlotPose()
    /// 눈에서 화면까지 거리(CSS perspective)
    var perspective: CGFloat = 1100
    /// 원근 중심 — 카드 가운데에서 위아래로 떨어진 거리
    var originY: CGFloat = 0

    /// - Parameters:
    ///   - size: 그 층의 크기(층 가운데가 카드 가운데)
    ///   - offset: 층을 옮기는 거리. `z`는 화면 쪽이 +.
    ///   - flipped: 뒷면처럼 처음부터 180도 뒤집힌 층
    ///   - inCard: 카드와 함께 도는 층인지(바닥 그림자는 돌지 않는다)
    func matrix(
        size: CGSize,
        offset: SIMD3<Double> = .zero,
        flipped: Bool = false,
        inCard: Bool = true,
        scaleX: CGFloat = 1
    ) -> CATransform3D {
        var m = Self.translate(-size.width / 2, -size.height / 2, 0)
        if scaleX != 1 { m = CATransform3DConcat(m, CATransform3DMakeScale(scaleX, 1, 1)) }
        m = CATransform3DConcat(m, Self.translate(offset.x, offset.y, offset.z))
        if flipped { m = CATransform3DConcat(m, Self.rotateY(180)) }
        if inCard { m = CATransform3DConcat(m, Self.rotateY(rotation)) }
        m = CATransform3DConcat(m, CATransform3DMakeScale(slot.scale, slot.scale, 1))
        m = CATransform3DConcat(m, Self.rotateY(slot.tilt))
        m = CATransform3DConcat(m, Self.translate(slot.x, slot.y, slot.z))
        m = CATransform3DConcat(m, Self.translate(0, -originY, 0))
        var p = CATransform3DIdentity
        p.m34 = -1 / perspective
        m = CATransform3DConcat(m, p)
        m = CATransform3DConcat(m, Self.translate(0, originY, 0))
        return CATransform3DConcat(m, Self.translate(size.width / 2, size.height / 2, 0))
    }

    func projection(
        size: CGSize,
        offset: SIMD3<Double> = .zero,
        flipped: Bool = false,
        inCard: Bool = true,
        scaleX: CGFloat = 1
    ) -> ProjectionTransform {
        ProjectionTransform(matrix(size: size, offset: offset, flipped: flipped, inCard: inCard, scaleX: scaleX))
    }

    /// 앞면이 화면을 보고 있는지 — 원근까지 넣어 앞면 모서리 셋의 감김 방향으로 잰다
    func showsFront(size: CGSize, depth: CGFloat) -> Bool {
        let m = matrix(size: size, offset: [0, 0, Double(depth)])
        func project(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let w = x * m.m14 + y * m.m24 + m.m44
            return CGPoint(x: (x * m.m11 + y * m.m21 + m.m41) / w, y: (x * m.m12 + y * m.m22 + m.m42) / w)
        }
        let a = project(0, 0)
        let b = project(size.width, 0)
        let c = project(0, size.height)
        let cross = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
        return cross >= 0
    }

    private static func translate(_ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> CATransform3D {
        CATransform3DMakeTranslation(x, y, z)
    }

    /// CSS rotateY 와 같은 방향(양수면 오른쪽 끝이 멀어진다)
    private static func rotateY(_ degrees: Double) -> CATransform3D {
        let r = degrees * .pi / 180
        var t = CATransform3DIdentity
        t.m11 = cos(r)
        t.m13 = -sin(r)
        t.m31 = sin(r)
        t.m33 = cos(r)
        return t
    }
}

// MARK: - 3D 카드

/// 앞뒤 두 면 사이에 띠 색 두께를 겹겹이 쌓고, 보이는 면에 조명을 입혀 3D 자리에 그린다.
struct VelvetCard3D<Front: View, Back: View>: View {
    let size: CGSize
    let cornerRadius: CGFloat
    let thickness: CGFloat
    let edge: VelvetRGB
    let space: VelvetSpace
    /// 옆 카드를 흐리게 덮는 정도
    var veil: Double = 0
    /// 면 조명 · 테두리 빛의 세기(0~1). 0이면 그리지 않는다.
    /// 작은 카드(MY 칸)는 꺼서 납작하게 보이게 하고(두께만 남는다), 무대의 옆 카드는 가운데로 올수록 서서히 켠다.
    var lighting: Double = 1

    private var isLit: Bool { lighting > 0 }
    @ViewBuilder let front: Front
    @ViewBuilder let back: Back

    /// 큰 카드(250pt) 대비 크기 — 테두리 빛 굵기를 맞춘다
    private var unit: CGFloat { size.width / StyleCardMetrics.size.width }

    /// 두께 한 겹씩의 깊이. 두 면 바로 안쪽까지 0.5pt 간격.
    private var edgeDepths: [CGFloat] {
        let inner = max(0, thickness / 2 - 0.3)
        let count = max(3, Int((inner * 2) / 0.5) + 1)
        return (0..<count).map { -inner + CGFloat($0) * (inner * 2) / CGFloat(count - 1) }
    }

    var body: some View {
        let light = VelvetLighting(angle: space.rotation)
        let faceDepth = thickness / 2
        let frontShowing = space.showsFront(size: size, depth: faceDepth)
        let edgeColor = light.edgeColor(edge)

        ZStack {
            ForEach(edgeDepths, id: \.self) { depth in
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(edgeColor)
                    .frame(width: size.width, height: size.height)
                    .projectionEffect(space.projection(size: size, offset: [0, 0, Double(depth)]))
            }

            faces(frontShowing: frontShowing, light: light)
                .projectionEffect(space.projection(size: size, offset: [0, 0, Double(faceDepth)], flipped: !frontShowing))

            if isLit {
                bloomRing(light)
                    .projectionEffect(space.projection(
                        size: bloomSize,
                        offset: [0, 0, Double(faceDepth + 0.2)],
                        flipped: !frontShowing
                    ))
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// 앞뒤 두 면을 늘 두고 보이는 면만 켠다. 옆면을 지날 때마다 면을 새로 만들면 그 프레임이 무겁다 —
    /// 카드를 고르면 한 바퀴 돌아 넘기는 동안 두 번 바뀌고, 뒷면은 큰 그림에 필터가 넷이다.
    /// 면 그림은 돌아도 바뀌지 않으니 한 번 그려 둔 판(drawingGroup)을 쓰고, 조명만 매 프레임 그린다.
    private func faces(frontShowing: Bool, light: VelvetLighting) -> some View {
        ZStack {
            front
                .frame(width: size.width, height: size.height)
                .drawingGroup()
                .opacity(frontShowing ? 1 : 0)
            back
                .frame(width: size.width, height: size.height)
                .drawingGroup()
                .opacity(frontShowing ? 0 : 1)
        }
        .frame(width: size.width, height: size.height)
        .overlay {
            if isLit {
                VelvetFaceLighting(light: light, isBack: !frontShowing, size: size, cornerRadius: cornerRadius, unit: unit)
                    .opacity(lighting)
            }
        }
        .overlay {
            Color(hex: "#E9E4F5").opacity(veil)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        // 조명(무지개 결 · 반사 띠 · 테두리 빛)은 카드가 도는 만큼 매 프레임 바뀐다. 그냥 합성(compositingGroup)하면
        // 이 그라데이션을 메인 스레드에서 CPU로 다시 칠해(실기기 측정: 넘길 때 프레임당 15~22ms) 프레임이 끊겼다.
        // 한 덩어리로 합성하는 건 같고, 그리기만 GPU(Metal)로 옮긴다.
        .drawingGroup()
    }

    private var bloomInset: CGFloat { 5 * unit }

    private var bloomSize: CGSize {
        CGSize(width: size.width + bloomInset * 2, height: size.height + bloomInset * 2)
    }

    /// 둥근 테두리 바깥으로 번지는 빛
    private func bloomRing(_ light: VelvetLighting) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius + bloomInset)
            .strokeBorder(
                VelvetConic.gradient(
                    from: light.rimAngle - 45,
                    stops: [(0, 0), (45, 1), (90, 0), (360, 0)]
                ),
                lineWidth: 6 * unit
            )
            .frame(width: bloomSize.width, height: bloomSize.height)
            .blur(radius: 5 * unit)
            // 매 프레임 바뀌는 그라데이션이라 GPU로 그린다(faces 참고). 번짐이 판 밖으로 퍼지므로 둘레를 넉넉히 두고 묶은 뒤 크기는 되돌린다.
            .padding(bloomOverflow)
            .drawingGroup()
            .padding(-bloomOverflow)
            .opacity(light.rimOpacity * 0.9 * lighting)
            .allowsHitTesting(false)
    }

    /// 번짐(blur 5)이 판 밖으로 퍼지는 폭보다 넉넉하게
    private var bloomOverflow: CGFloat { 20 * unit }
}

/// 보이는 면 위에 겹치는 빛 — 무지개 결 · 반사 띠 · 그늘 · 모서리 반사 · 테두리 빛
private struct VelvetFaceLighting: View {
    let light: VelvetLighting
    let isBack: Bool
    let size: CGSize
    let cornerRadius: CGFloat
    let unit: CGFloat

    private static let holo = Gradient(colors: [
        Color(hex: "#FF9AD5"), Color(hex: "#9AD8FF"), Color(hex: "#C9FF9A"), Color(hex: "#FFE29A"),
        Color(hex: "#D0A6FF"), Color(hex: "#9AFFEA"), Color(hex: "#FF9AD5")
    ])

    private static let spec = Gradient(stops: [
        .init(color: .white.opacity(0), location: 0.38),
        .init(color: .white.opacity(0.15), location: 0.45),
        .init(color: .white.opacity(0.85), location: 0.50),
        .init(color: .white.opacity(0.15), location: 0.55),
        .init(color: .white.opacity(0), location: 0.62)
    ])

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        ZStack {
            VelvetTiledBand(gradient: Self.holo, angle: 115, tileScale: 3, position: light.holoPosition, size: size)
                .blendMode(isBack ? .screen : .multiply)
                .opacity(isBack ? 0.12 : 0.16)

            VelvetTiledBand(gradient: Self.spec, angle: 105, tileScale: 2.6, position: light.specPosition, size: size)
                .blendMode(.screen)
                .opacity(light.specOpacity)

            Color(hex: "#0B0716").opacity(light.shade)

            LinearGradient(
                stops: [.init(color: .white, location: 0), .init(color: .white.opacity(0), location: 0.7)],
                startPoint: light.fresnelFromLeading ? .leading : .trailing,
                endPoint: light.fresnelFromLeading ? .trailing : .leading
            )
            .opacity(light.fresnel)

            shape.strokeBorder(bevel, lineWidth: 1.6 * unit)

            shape.strokeBorder(
                VelvetConic.gradient(from: light.rimAngle - 70, stops: [(0, 0), (70, 0.44), (140, 0), (360, 0)]),
                lineWidth: 7 * unit
            )
            .opacity(light.rimOpacity)

            shape.strokeBorder(
                VelvetConic.gradient(from: light.rimAngle - 40, stops: [(0, 0), (26, 0.9), (40, 1), (54, 0.9), (80, 0), (360, 0)]),
                lineWidth: 2.2 * unit
            )
            .opacity(light.rimOpacity)
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 위 왼쪽은 밝게, 아래 오른쪽은 어둡게 깎인 면
    private var bevel: LinearGradient {
        let top = isBack ? 0.44 : 0.55
        let bottom = isBack ? 0.38 : 0.13
        return LinearGradient(
            stops: [
                .init(color: .white.opacity(top), location: 0),
                .init(color: .white.opacity(0), location: isBack ? 0.32 : 0.3),
                .init(color: .black.opacity(0), location: isBack ? 0.68 : 0.7),
                .init(color: .black.opacity(bottom), location: 1)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

/// CSS conic-gradient(위가 0, 시계 방향)를 SwiftUI 각도 그라데이션으로
enum VelvetConic {
    /// - Parameter stops: (도, 흰색 투명도)
    static func gradient(from degrees: Double, stops: [(Double, Double)]) -> AngularGradient {
        let start = degrees - 90
        return AngularGradient(
            stops: stops.map { .init(color: .white.opacity($0.1), location: $0.0 / 360) },
            center: .center,
            startAngle: .degrees(start),
            endAngle: .degrees(start + 360)
        )
    }
}

/// 면보다 넓게 깔린 줄무늬 그라데이션을 옆으로 밀어 지나가게 한다(CSS background-size · position · repeat)
private struct VelvetTiledBand: View {
    let gradient: Gradient
    /// CSS 각도(위가 0, 시계 방향)
    let angle: Double
    /// 면 폭 대비 한 장 폭
    let tileScale: CGFloat
    /// background-position(%)
    let position: Double
    let size: CGSize

    var body: some View {
        let tileWidth = size.width * tileScale
        var x = (size.width - tileWidth) * position / 100
        x = x.truncatingRemainder(dividingBy: tileWidth)
        if x > 0 { x -= tileWidth }
        let points = Self.points(angle: angle, width: tileWidth, height: size.height)

        return ZStack(alignment: .topLeading) {
            ForEach(0..<2, id: \.self) { index in
                LinearGradient(gradient: gradient, startPoint: points.start, endPoint: points.end)
                    .frame(width: tileWidth, height: size.height)
                    .offset(x: x + CGFloat(index) * tileWidth)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }

    /// CSS linear-gradient 각도의 시작 · 끝점(그라데이션 선 길이까지 CSS와 같게)
    private static func points(angle: Double, width: CGFloat, height: CGFloat) -> (start: UnitPoint, end: UnitPoint) {
        let r = angle * .pi / 180
        let dx = sin(r)
        let dy = -cos(r)
        let half = (abs(width * dx) + abs(height * dy)) / 2
        return (
            UnitPoint(x: (width / 2 - dx * half) / width, y: (height / 2 - dy * half) / height),
            UnitPoint(x: (width / 2 + dx * half) / width, y: (height / 2 + dy * half) / height)
        )
    }
}

// MARK: - 앞면 · 뒷면

/// 앞면 — 흰 카드 위에 벨벳 그림, 아래 이름과 설명 세 줄
struct VelvetCardFront: View {
    let style: any StyleSelectable
    let belt: BeltRank

    var body: some View {
        ZStack(alignment: .top) {
            Color.white

            Color.clear
                .frame(width: 240, height: 240)
                .overlay {
                    style.velvetArt(belt: belt).swiftUIImage
                        .resizable()
                        .scaledToFill()
                }
                .clipShape(RoundedRectangle(cornerRadius: 33))
                .padding(.top, 5)
                // 그림 이름(에셋 경로)을 읽지 않게 한다. 무엇인지는 아래 제목이 읽는다.
                .accessibilityHidden(true)

            VStack(spacing: 12) {
                Text(style.fullTitle)
                    .font(.cookieRun.custom(weight: .black, size: 29))
                    .foregroundStyle(Color(hex: "#111111"))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)

                Text(style.cardDescription)
                    .font(.pretendard.custom(weight: .medium, size: 12.5))
                    .foregroundStyle(Color(hex: "#2B2B2B"))
                    .multilineTextAlignment(.center)
                    .lineSpacing(5)
                    .minimumScaleFactor(0.85)
            }
            .frame(width: 214, height: 195)
            .padding(.top, 245)
        }
        .frame(width: StyleCardMetrics.size.width, height: StyleCardMetrics.size.height)
    }
}

/// 뒷면 — 먹색 카드에 분류 · 이름, 가운데 흐린 회색 그림, 아래 OSS 로고
struct VelvetCardBack: View {
    let category: String
    let style: any StyleSelectable
    let belt: BeltRank

    var body: some View {
        ZStack(alignment: .top) {
            Color(hex: "#232323")

            ghost

            RoundedRectangle(cornerRadius: 28)
                .strokeBorder(Color.white.opacity(0.17), lineWidth: 1.5)
                .padding(12)

            Text(category)
                .font(.pretendard.custom(weight: .semiBold, size: 16))
                .foregroundStyle(Color(hex: "#8D8D8D"))
                .frame(height: 16)
                .padding(.top, 44)

            Text(style.fullTitle)
                .font(.cookieRun.custom(weight: .black, size: 30))
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 16)
                .padding(.top, 72)

            VStack {
                Spacer()
                Assets.Splash.logo.swiftUIImage
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 56, height: 20)
                    .foregroundStyle(Color(hex: "#A8A8A8"))
                    .accessibilityLabel("OSS")
                    .padding(.bottom, 34)
            }
        }
        .frame(width: StyleCardMetrics.size.width, height: StyleCardMetrics.size.height)
    }

    /// 캐릭터 덩어리 가운데를 카드 가운데에 맞추고 크게 — 양옆은 잘려도 된다
    @ViewBuilder
    private var ghost: some View {
        if let pose = VelvetPose(style: style) {
            let box = pose.characterBox
            let boxWidth = box.maxX - box.minX
            let boxHeight = box.maxY - box.minY
            let centerX = (box.minX + box.maxX) / 2
            let centerY = (box.minY + box.maxY) / 2
            let side = min(310 / boxWidth, 340 / boxHeight)
            let radiusX = boxWidth * side * 0.62
            let radiusY = boxHeight * side * 0.62

            Color.clear
                .frame(width: StyleCardMetrics.size.width, height: StyleCardMetrics.size.height)
                .overlay(alignment: .topLeading) {
                    pose.image(for: belt).swiftUIImage
                        .resizable()
                        .frame(width: side, height: side)
                        .grayscale(1)
                        .colorMultiply(Color(white: 0.42))
                        .contrast(1.15)
                        .mask {
                            RadialGradient(
                                stops: [.init(color: .black, location: 0.6), .init(color: .clear, location: 1)],
                                center: .center,
                                startRadius: 0,
                                endRadius: radiusX
                            )
                            .frame(width: radiusX * 2, height: radiusX * 2)
                            .scaleEffect(x: 1, y: radiusY / radiusX)
                            .position(x: centerX * side, y: centerY * side)
                        }
                        .offset(x: 125 - centerX * side, y: 262 - centerY * side)
                }
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Preview

#Preview("VelvetCard - 띠 5색 앞 · 뒤") {
    ScrollView {
        VStack(spacing: 24) {
            ForEach([BeltRank.white, .blue, .purple, .brown, .black], id: \.self) { belt in
                HStack(spacing: 16) {
                    ForEach([-14.0, 194.0], id: \.self) { angle in
                        VelvetCard3D(
                            size: StyleCardMetrics.size,
                            cornerRadius: StyleCardMetrics.cornerRadius,
                            thickness: StyleCardMetrics.thickness,
                            edge: belt.velvet.edge,
                            space: VelvetSpace(rotation: angle)
                        ) {
                            VelvetCardFront(style: SubmissionType.chokes, belt: belt)
                        } back: {
                            VelvetCardBack(category: "서브미션", style: SubmissionType.chokes, belt: belt)
                        }
                        .scaleEffect(0.6)
                        .frame(width: 150, height: 270)
                    }
                }
            }
        }
        .padding()
    }
    .background(Color(hex: "#15141B"))
}

// swiftlint:enable identifier_name large_tuple
