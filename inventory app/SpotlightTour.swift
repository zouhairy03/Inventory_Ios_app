//
//  SpotlightTour.swift
//  inventory app
//
//  A first-run spotlight tour. Targeted views register their on-screen frame via
//  an anchor preference; the overlay dims the screen, cuts out the target, and
//  shows a caption + arrow pointing at it. Steps that live on other tabs use a
//  centered caption that points toward the tab bar.
//
//  Usage:
//    1. Mark a view:  .tourAnchor(.scan)
//    2. Host overlay: .spotlightTour(isActive: $showTour, steps: [...])
//

import SwiftUI

// MARK: - Tour targets

enum TourTarget: String, Equatable {
    case scan, aiRow, today, receipts
    // Tab-bar / off-screen targets (no precise anchor; point at the tab bar).
    case inventoryTab, expensesTab
}

// MARK: - A single step

struct TourStep: Identifiable {
    let id = UUID()
    let target: TourTarget
    let titleKey: String
    let bodyKey: String
    /// If true, this step has no live anchor — show a centered card pointing down
    /// to the tab bar (used for other-tab features).
    var pointsToTabBar: Bool = false
    /// If true, point UP to the top toolbar (used for the receipts icon).
    var pointsToTop: Bool = false
}

// MARK: - Anchor preference plumbing

struct TourAnchorKey: PreferenceKey {
    static var defaultValue: [TourTarget: Anchor<CGRect>] = [:]
    static func reduce(value: inout [TourTarget: Anchor<CGRect>],
                       nextValue: () -> [TourTarget: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    /// Register this view as a tour target so the overlay can spotlight it.
    func tourAnchor(_ target: TourTarget) -> some View {
        anchorPreference(key: TourAnchorKey.self, value: .bounds) { [target: $0] }
    }

    /// Host the spotlight overlay. Place on the screen that contains the anchors.
    func spotlightTour(isActive: Binding<Bool>, steps: [TourStep],
                       onStep: ((TourTarget) -> Void)? = nil) -> some View {
        modifier(SpotlightTourModifier(isActive: isActive, steps: steps, onStep: onStep))
    }
}

// MARK: - Overlay modifier

private struct SpotlightTourModifier: ViewModifier {
    @Binding var isActive: Bool
    let steps: [TourStep]
    var onStep: ((TourTarget) -> Void)? = nil
    @State private var index = 0

    func body(content: Content) -> some View {
        content
            .overlayPreferenceValue(TourAnchorKey.self) { anchors in
                if isActive, index < steps.count {
                    GeometryReader { proxy in
                        SpotlightOverlay(
                            step: steps[index],
                            stepNumber: index + 1,
                            stepCount: steps.count,
                            rect: rect(for: steps[index], anchors: anchors, proxy: proxy),
                            onNext: advance,
                            onSkip: finish
                        )
                    }
                    .ignoresSafeArea()
                    .transition(.opacity)
                }
            }
            .onChange(of: isActive) { _, active in
                if active { index = 0; onStep?(steps.first?.target ?? .scan) }
            }
            .onChange(of: index) { _, i in
                if isActive, i < steps.count { onStep?(steps[i].target) }
            }
    }

    private func rect(for step: TourStep,
                      anchors: [TourTarget: Anchor<CGRect>],
                      proxy: GeometryProxy) -> CGRect? {
        guard !step.pointsToTabBar, let a = anchors[step.target] else { return nil }
        return proxy[a]
    }

    private func advance() {
        withAnimation(.easeInOut(duration: 0.25)) {
            if index + 1 < steps.count { index += 1 } else { finish() }
        }
    }
    private func finish() {
        withAnimation { isActive = false }
        index = 0
        Haptics.tap()
    }
}

// MARK: - The overlay visual

private struct SpotlightOverlay: View {
    let step: TourStep
    let stepNumber: Int
    let stepCount: Int
    let rect: CGRect?            // nil = no live anchor (tab-bar step)
    let onNext: () -> Void
    let onSkip: () -> Void

    private let pad: CGFloat = 8
    @State private var bounce = false       // drives the bouncing arrow + ring pulse

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Dim layer with a cutout over the (possibly synthetic) target.
                dimWithCutout(in: geo)
                    .onTapGesture { onNext() }

                // Highlight ring around the target — pulses to draw the eye.
                if let r = effectiveRect(in: geo) {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.white, lineWidth: 2.5)
                        .frame(width: r.width, height: r.height)
                        .position(x: r.midX, y: r.midY)
                        .scaleEffect(bounce ? 1.05 : 0.97)
                        .opacity(bounce ? 1 : 0.65)
                        .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: bounce)
                        .allowsHitTesting(false)
                }

                // Bouncing curved arrow pointing from the caption toward the target.
                pointingArrow(in: geo)

                // Caption card.
                captionCard(in: geo)
            }
        }
        .onAppear { bounce = true }
    }

    /// The rect to highlight. Real anchor when present; otherwise a synthetic
    /// box at the top (toolbar) or bottom (tab bar) of the screen.
    private func effectiveRect(in geo: GeometryProxy) -> CGRect? {
        if let r = highlightRect { return r }
        let w = geo.size.width
        if step.pointsToTop {
            // Top-left toolbar area (receipts icon).
            return CGRect(x: 8, y: 44, width: 56, height: 44)
        }
        if step.pointsToTabBar {
            // The tab bar strip across the bottom.
            return CGRect(x: 12, y: geo.size.height - 92, width: w - 24, height: 56)
        }
        return nil
    }

    /// A curved arrow connecting the caption to the target: it starts near the
    /// caption's edge and curves to the target, so direction always reads right.
    @ViewBuilder
    private func pointingArrow(in geo: GeometryProxy) -> some View {
        if let r = effectiveRect(in: geo) {
            let captionY = captionCenterY(in: geo)
            let targetBelowCaption = r.midY > captionY
            // Caption half-height (approx) to start the arrow just outside the card.
            let capHalf: CGFloat = 70
            // Start: just past the caption edge on the side facing the target.
            let start = CGPoint(x: geo.size.width / 2 + 40,
                                y: targetBelowCaption ? captionY + capHalf : captionY - capHalf)
            // End: just outside the target edge facing the caption.
            let end = CGPoint(x: r.midX,
                              y: targetBelowCaption ? r.minY - 6 : r.maxY + 6)
            let travel: CGFloat = targetBelowCaption ? 7 : -7   // bounce toward target
            // Bow the curve sideways so it reads as a hand-drawn pointer.
            let bowDir: CGFloat = targetBelowCaption ? 30 : -30

            CurvedArrow(start: start, end: end, bow: bowDir)
                .stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                .shadow(color: .black.opacity(0.5), radius: 3)
                .offset(y: bounce ? travel : 0)
                .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: bounce)
                .allowsHitTesting(false)
        }
    }

    /// Where the caption card's center sits vertically.
    private func captionCenterY(in geo: GeometryProxy) -> CGFloat {
        if step.pointsToTop { return 220 }                       // caption under top toolbar
        if step.pointsToTabBar { return geo.size.height - 230 }  // caption above tab bar
        guard let r = highlightRect else { return geo.size.height / 2 }
        let placeBelow = r.midY < geo.size.height / 2
        return placeBelow ? r.maxY + 130 : r.minY - 130
    }

    private var highlightRect: CGRect? {
        guard let r = rect else { return nil }
        return r.insetBy(dx: -pad, dy: -pad)
    }

    @ViewBuilder
    private func dimWithCutout(in geo: GeometryProxy) -> some View {
        if let r = effectiveRect(in: geo) {
            Rectangle()
                .fill(Color.black.opacity(0.78))
                .reverseMask {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .frame(width: r.width, height: r.height)
                        .position(x: r.midX, y: r.midY)
                }
        } else {
            Rectangle().fill(Color.black.opacity(0.78))
        }
    }

    private func captionCard(in geo: GeometryProxy) -> some View {
        cardContent
            .frame(maxWidth: 320)
            .position(x: geo.size.width / 2, y: captionCenterY(in: geo))
    }

    private var cardContent: some View {
        VStack(spacing: 12) {
            Text(step.titleKey.loc)
                .font(.headline).foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Text(step.bodyKey.loc)
                .font(.subheadline).foregroundStyle(.white.opacity(0.85))
                .multilineTextAlignment(.center)

            HStack(spacing: 6) {
                ForEach(0..<stepCount, id: \.self) { i in
                    Circle()
                        .fill(i == stepNumber - 1 ? Color.white : Color.white.opacity(0.35))
                        .frame(width: 7, height: 7)
                }
            }
            .padding(.top, 2)

            HStack(spacing: 12) {
                Button(action: onSkip) {
                    Text("tour.skip".loc)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.8))
                }
                Spacer()
                Button(action: onNext) {
                    Text(stepNumber == stepCount ? "tour.done".loc : "tour.next".loc)
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 22).padding(.vertical, 10)
                        .background(Capsule().fill(Color.white))
                        .foregroundStyle(.black)
                }
            }
            .padding(.top, 4)
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.black.opacity(0.92))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.12)))
        )
    }
}

// MARK: - Reverse mask helper (cutout)

private extension View {
    func reverseMask<Mask: View>(@ViewBuilder _ mask: () -> Mask) -> some View {
        self.mask {
            ZStack {
                Rectangle()
                mask().blendMode(.destinationOut)
            }
            .compositingGroup()
        }
    }
}

// MARK: - Curved arrow shape
//
// Draws a curved (hand-drawn style) arrow from `start` to `end` with an
// arrowhead at the end. Used to point from the caption to the target.

struct CurvedArrow: Shape {
    var start: CGPoint
    var end: CGPoint
    /// How much the line bows sideways (gives the curve its hand-drawn feel).
    var bow: CGFloat = 40

    func path(in rect: CGRect) -> Path {
        var p = Path()
        // Control point offset perpendicular to the start→end direction.
        let mid = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
        let dx = end.x - start.x
        let dy = end.y - start.y
        let len = max(sqrt(dx*dx + dy*dy), 1)
        // Perpendicular unit vector.
        let px = -dy / len
        let py = dx / len
        let control = CGPoint(x: mid.x + px * bow, y: mid.y + py * bow)

        p.move(to: start)
        p.addQuadCurve(to: end, control: control)

        // Arrowhead: direction = tangent at the end (end - control).
        let ax = end.x - control.x
        let ay = end.y - control.y
        let alen = max(sqrt(ax*ax + ay*ay), 1)
        let ux = ax / alen, uy = ay / alen
        let size: CGFloat = 14
        // Two barbs rotated ±28° from the incoming direction.
        func rotate(_ angle: CGFloat) -> CGPoint {
            let c = cos(angle), s = sin(angle)
            let rx = ux * c - uy * s
            let ry = ux * s + uy * c
            return CGPoint(x: end.x - rx * size, y: end.y - ry * size)
        }
        p.move(to: end); p.addLine(to: rotate(0.49))
        p.move(to: end); p.addLine(to: rotate(-0.49))
        return p
    }
}
