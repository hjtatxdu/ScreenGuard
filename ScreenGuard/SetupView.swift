//
//  SetupView.swift
//  ScreenGuard
//
//  启动后的时长选择界面：选多少分钟，就从此刻开始计时。
//

import SwiftUI

struct SetupView: View {

    @EnvironmentObject private var monitor: UsageMonitor
    @State private var minutes: Double = 45
    @State private var didLoadDefaults = false

    private let presets: [Double] = [15, 25, 30, 45, 60, 90]

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)

            VStack(spacing: 10) {
                Text("SCREEN GUARD")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .tracking(2.4)
                    .foregroundStyle(.white.opacity(0.35))

                Text("连续亮屏多久后提醒？")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(Int(minutes))")
                    .font(.system(size: 68, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(red: 0.95, green: 0.32, blue: 0.28))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("分钟")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .padding(.top, 22)

            Picker("提醒时长", selection: $minutes) {
                ForEach(1 ... 180, id: \.self) { value in
                    Text("\(value) 分钟").tag(Double(value))
                }
            }
            .pickerStyle(.wheel)
            .frame(maxWidth: 220)
            .frame(height: 170)
            .clipped()

            HStack(spacing: 8) {
                ForEach(presets, id: \.self) { value in
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) { minutes = value }
                    } label: {
                        Text("\(Int(value))")
                            .font(.system(size: 14, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(minutes == value ? .black : .white.opacity(0.7))
                            .frame(width: 44, height: 32)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(minutes == value ? Color.white : Color.white.opacity(0.12))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 6)

            Spacer(minLength: 20)

            Button {
                monitor.startMonitoring(minutes: minutes)
            } label: {
                Text("开始监控")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(red: 0.85, green: 0.18, blue: 0.16))
                    )
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 28)

            Text("开始后建议用「引导式访问」锁定本 App；长按屏幕 2 秒进入设置")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.28))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .padding(.top, 14)

            Spacer(minLength: 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .onAppear {
            guard !didLoadDefaults else { return }
            didLoadDefaults = true
            minutes = monitor.settings.thresholdMinutes
        }
    }
}
