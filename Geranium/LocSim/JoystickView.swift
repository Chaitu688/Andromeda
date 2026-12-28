//
//  JoystickView.swift
//  Andromeda
//
//  Developed by son3ra1n.
//

import SwiftUI
import CoreLocation

struct JoystickView: View {
    @Binding var isActive: Bool
    var onMove: (CLLocationCoordinate2D) -> Void
    @Binding var currentCoordinate: CLLocationCoordinate2D
    var pausesWhenSceneInactive = true
    var compact = false
    var externalSpeed: Double? = nil

    @State private var dragOffset: CGSize = .zero
    @State private var isDragging = false
    @State private var selectedSpeed: SpeedMode = .walk
    @StateObject private var movement = JoystickMovementController()
    @Environment(\.scenePhase) private var scenePhase

    enum SpeedMode: String, CaseIterable {
        case walk = "🚶"
        case run = "🏃"
        case bike = "🚴"
        case car = "🚗"

        var label: String {
            switch self {
            case .walk: return "Walk"
            case .run: return "Run"
            case .bike: return "Bike"
            case .car: return "Car"
            }
        }

        var speed: Double {
            switch self {
            case .walk: return 1.4
            case .run: return 3.3
            case .bike: return 6.9
            case .car: return 16.7
            }
        }
    }

    private let joystickSize: CGFloat = 140
    private let knobSize: CGFloat = 55
    private let maxDrag: CGFloat = 42

    var body: some View {
        Group {
            if compact {
                joystickControl
            } else {
        VStack(spacing: 0) {
            Spacer()

            HStack(alignment: .bottom) {
                // Speed Selector
                VStack(spacing: 6) {
                    ForEach(SpeedMode.allCases, id: \.self) { mode in
                        Button(action: {
                            selectedSpeed = mode
                            movement.speed = externalSpeed ?? mode.speed
                        }) {
                            Text(mode.rawValue)
                                .font(.system(size: 20))
                                .frame(width: 40, height: 40)
                                .background(
                                    selectedSpeed == mode
                                        ? Color.indigo.opacity(0.9)
                                        : Color.black.opacity(0.3)
                                )
                                .clipShape(Circle())
                                .overlay(
                                    Circle()
                                        .stroke(selectedSpeed == mode ? Color.white.opacity(0.5) : Color.clear, lineWidth: 2)
                                )
                        }
                    }

                    Text(selectedSpeed.label)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white.opacity(0.8))
                }
                .padding(.leading, 20)
                .padding(.bottom, 30)

                Spacer()

                // Joystick
                joystickControl
                .padding(.trailing, 20)
                .padding(.bottom, 20)
            }
        }
            }
        }
        .onChange(of: externalSpeed) { _ in pauseInput() }
        .onDisappear {
            pauseInput()
        }
        .onChange(of: scenePhase) { phase in
            if pausesWhenSceneInactive && phase != .active { pauseInput() }
        }
        .onChange(of: isActive) { active in
            if !active { pauseInput() }
        }
        .onChange(of: currentCoordinate.latitude) { _ in
            movement.synchronize(with: currentCoordinate)
        }
        .onChange(of: currentCoordinate.longitude) { _ in
            movement.synchronize(with: currentCoordinate)
        }
    }

    private var joystickControl: some View {
                ZStack {
                    Circle()
                        .fill(compact ? Color(white: 0.25).opacity(0.72) : Color.black.opacity(0.25))
                        .frame(width: joystickSize, height: joystickSize)
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.15), lineWidth: 2)
                        )

                    // Direction indicators
                    ForEach(0..<8, id: \.self) { i in
                        let angle = Double(i) * 45.0
                        let radius = Double(joystickSize / 2 - 12)
                        Circle()
                            .fill(Color.white.opacity(0.1))
                            .frame(width: 6, height: 6)
                            .offset(
                                x: CGFloat(cos(angle * .pi / 180) * radius),
                                y: CGFloat(sin(angle * .pi / 180) * radius)
                            )
                    }

                    // Knob
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: compact ? [Color.white, Color.white] : [Color.indigo.opacity(0.9), Color.indigo],
                                center: .center,
                                startRadius: 0,
                                endRadius: knobSize / 2
                            )
                        )
                        .frame(width: knobSize, height: knobSize)
                        .shadow(color: compact ? .black.opacity(0.2) : .indigo.opacity(0.5), radius: isDragging ? 15 : 8, x: 0, y: 0)
                        .overlay(
                            Image(systemName: "location.north.fill")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.white)
                                .rotationEffect(.degrees(dragAngle))
                                .opacity(compact ? 0 : 1)
                        )
                        .offset(dragOffset)
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    let distance = sqrt(pow(value.translation.width, 2) + pow(value.translation.height, 2))
                                    let clampedDistance = min(distance, maxDrag)
                                    let angle = atan2(value.translation.height, value.translation.width)

                                    dragOffset = CGSize(
                                        width: cos(angle) * clampedDistance,
                                        height: sin(angle) * clampedDistance
                                    )

                                    guard isActive else { return }
                                    isDragging = true
                                    movement.speed = externalSpeed ?? selectedSpeed.speed
                                    movement.updateInput(
                                        x: Double(dragOffset.width / maxDrag),
                                        y: Double(dragOffset.height / maxDrag),
                                        startingAt: currentCoordinate,
                                        onMove: onMove
                                    )
                                }
                                .onEnded { _ in
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                                        dragOffset = .zero
                                    }
                                    isDragging = false
                                    movement.pause()
                                }
                        )
                }
            .frame(width: joystickSize, height: joystickSize)
    }

    private var dragAngle: Double {
        guard dragOffset != .zero else { return 0 }
        let angle = atan2(dragOffset.height, dragOffset.width)
        return (angle * 180 / .pi) + 90
    }

    private func pauseInput() {
        movement.pause()
        isDragging = false
        dragOffset = .zero
    }
}
