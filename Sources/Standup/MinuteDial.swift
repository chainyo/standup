import SwiftUI

enum MinuteDialMath {
    static func progress(for minutes: Int) -> Double {
        Double(ReminderSchedule.clamped(minutes))
            / Double(ReminderSchedule.maximumMinutes)
    }

    static func minutes(at location: CGPoint, in size: CGSize) -> Int {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let deltaX = location.x - center.x
        let deltaY = location.y - center.y

        var radians = atan2(deltaY, deltaX) + (.pi / 2)
        if radians < 0 {
            radians += 2 * .pi
        }

        let rawMinutes = Int(
            round(
                radians
                    / (2 * .pi)
                    * Double(ReminderSchedule.maximumMinutes)
            )
        )

        return rawMinutes == 0
            ? ReminderSchedule.maximumMinutes
            : ReminderSchedule.clamped(rawMinutes)
    }
}

struct MinuteDial: View {
    @Binding var minutes: Int
    let onCommit: (Int) -> Void

    private let ringSize: CGFloat = 244
    private let knobSize: CGFloat = 34

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let progress = MinuteDialMath.progress(for: minutes)
            let radius = min(size.width, size.height) / 2 - (knobSize / 2) - 5

            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.08), lineWidth: 9)

                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        AngularGradient(
                            colors: [
                                Color(red: 0.38, green: 0.35, blue: 0.96),
                                Color(red: 0.72, green: 0.35, blue: 0.88),
                                Color(red: 1.00, green: 0.62, blue: 0.14)
                            ],
                            center: .center,
                            startAngle: .degrees(-90),
                            endAngle: .degrees(270)
                        ),
                        style: StrokeStyle(
                            lineWidth: 9,
                            lineCap: .round
                        )
                    )
                    .rotationEffect(.degrees(-90))

                tickMarks(radius: radius)
                dialLabels(radius: radius)

                VStack(spacing: 1) {
                    Text("\(minutes)")
                        .font(.system(size: 56, weight: .semibold, design: .rounded))
                        .contentTransition(.numericText())

                    Text(minutes == 1 ? "minute" : "minutes")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                knob(radius: radius, progress: progress)
            }
            .frame(width: ringSize, height: ringSize)
            .position(x: size.width / 2, y: size.height / 2)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        minutes = MinuteDialMath.minutes(
                            at: gesture.location,
                            in: size
                        )
                    }
                    .onEnded { gesture in
                        let selectedMinutes = MinuteDialMath.minutes(
                            at: gesture.location,
                            in: size
                        )
                        minutes = selectedMinutes
                        onCommit(selectedMinutes)
                    }
            )
            .accessibilityElement()
            .accessibilityLabel("Reminder interval")
            .accessibilityValue("\(minutes) minutes")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    minutes = ReminderSchedule.clamped(minutes + 1)
                case .decrement:
                    minutes = ReminderSchedule.clamped(minutes - 1)
                @unknown default:
                    return
                }
                onCommit(minutes)
            }
        }
        .frame(width: ringSize + knobSize, height: ringSize + knobSize)
    }

    @ViewBuilder
    private func tickMarks(radius: CGFloat) -> some View {
        ForEach(0..<60, id: \.self) { tick in
            let isMajor = tick.isMultiple(of: 5)

            Capsule()
                .fill(Color.primary.opacity(isMajor ? 0.34 : 0.15))
                .frame(width: isMajor ? 1.5 : 1, height: isMajor ? 8 : 4)
                .offset(y: -radius + 18)
                .rotationEffect(.degrees(Double(tick) * 6))
        }
    }

    @ViewBuilder
    private func dialLabels(radius: CGFloat) -> some View {
        dialLabel("120", angle: 0, radius: radius)
        dialLabel("30", angle: 90, radius: radius)
        dialLabel("60", angle: 180, radius: radius)
        dialLabel("90", angle: 270, radius: radius)
    }

    private func dialLabel(
        _ text: String,
        angle: Double,
        radius: CGFloat
    ) -> some View {
        let radians = angle * .pi / 180

        return Text(text)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(.secondary)
            .offset(
                x: CGFloat(sin(radians)) * (radius - 36),
                y: -CGFloat(cos(radians)) * (radius - 36)
            )
    }

    private func knob(radius: CGFloat, progress: Double) -> some View {
        let angle = progress * 2 * Double.pi

        return ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.48, green: 0.40, blue: 0.98),
                            Color(red: 0.98, green: 0.52, blue: 0.20)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Image(systemName: "figure.stand")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: knobSize, height: knobSize)
        .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
        .offset(
            x: CGFloat(sin(angle)) * radius,
            y: -CGFloat(cos(angle)) * radius
        )
    }
}
