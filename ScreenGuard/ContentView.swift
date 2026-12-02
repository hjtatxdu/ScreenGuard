//
//  ContentView.swift
//  ScreenGuard
//

import SwiftUI
import UIKit

struct ContentView: View {

    @EnvironmentObject private var monitor: UsageMonitor
    @State private var showSettings = false

    var body: some View {
        Group {
            if monitor.isRunning {
                monitoringScreen
            } else {
                SetupView()
            }
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings) {
            SettingsView().environmentObject(monitor)
        }
    }

    private var monitoringScreen: some View {
        GeometryReader { geo in
            ZStack {
                backdrop

                Group {
                    if monitor.isAlerting {
                        AlertCaption(text: monitor.captionText,
                                     progress: monitor.fillProgress,
                                     resetMinutes: Int(monitor.settings.resetMinutes),
                                     box: geo.size)
                    } else {
                        IdleStatus(minutes: monitor.elapsedMinutes)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .contentShape(Rectangle())
            // 长按 2 秒进入设置（避免使用时误触）
            .onLongPressGesture(minimumDuration: 2.0) { showSettings = true }
        }
        .ignoresSafeArea()
    }

    private var backdrop: some View {
        ZStack {
            Color.black
            Color(red: 0.42, green: 0.03, blue: 0.03)
                .opacity(monitor.isAlerting ? monitor.fillProgress * 0.9 : 0)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.8), value: monitor.fillProgress)
    }
}

// MARK: - 阶梯放大的字幕

struct AlertCaption: View {

    let text: String
    let progress: Double
    let resetMinutes: Int
    let box: CGSize

    var body: some View {
        let baseSize: CGFloat = 22
        let emptySize = Self.fillingFontSize(for: text, in: box)
        let fontSize = baseSize + (emptySize - baseSize) * CGFloat(min(max(progress, 0), 1))

        VStack(spacing: max(8, fontSize * 0.22)) {
            Text(text)
                .font(.system(size: fontSize, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: Color.red.opacity(0.85), radius: max(4, fontSize * 0.22))
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.45)
                .frame(maxWidth: box.width * 0.94)

            if progress < 0.45 {
                Text("请关闭屏幕，休息 \(resetMinutes) 分钟")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .opacity(1 - progress / 0.45)
            }
        }
        .animation(.easeOut(duration: 0.45), value: fontSize)
    }

    /// 二分查找「刚好铺满可用区域」的字号
    static func fillingFontSize(for text: String, in box: CGSize) -> CGFloat {
        let maxWidth = box.width * 0.94
        let maxHeight = box.height * 0.6

        var low: CGFloat = 20
        var high: CGFloat = 4000

        for _ in 0 ..< 22 {
            let mid = (low + high) / 2
            let font = UIFont.systemFont(ofSize: mid, weight: .heavy)
            let rect = (text as NSString).boundingRect(
                with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: [.font: font],
                context: nil
            )
            if rect.width <= maxWidth && rect.height <= maxHeight {
                low = mid
            } else {
                high = mid
            }
        }
        return low
    }
}

// MARK: - 未触发时的常驻状态

struct IdleStatus: View {

    let minutes: Int

    var body: some View {
        VStack {
            Spacer()
            HStack(spacing: 6) {
                Circle()
                    .fill(Color.green.opacity(0.7))
                    .frame(width: 6, height: 6)
                Text("监控中 · 已连续亮屏 \(minutes) 分钟")
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
            }
            .foregroundStyle(.white.opacity(0.32))
            .padding(.bottom, 34)
        }
    }
}

// MARK: - 设置

struct SettingsView: View {

    @EnvironmentObject private var monitor: UsageMonitor
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("阈值") {
                    Stepper(value: doubleBinding(\.thresholdMinutes), in: 5 ... 180, step: 5) {
                        Text("提示阈值：\(Int(monitor.settings.thresholdMinutes)) 分钟")
                    }
                    Stepper(value: doubleBinding(\.growMinutes), in: 1 ... 30, step: 1) {
                        Text("放大到铺满屏幕：\(Int(monitor.settings.growMinutes)) 分钟")
                    }
                    Stepper(value: doubleBinding(\.resetMinutes), in: 1 ... 60, step: 1) {
                        Text("熄屏超过多久才重置：\(Int(monitor.settings.resetMinutes)) 分钟")
                    }
                }

                Section {
                    Toggle("前台时保持屏幕常亮", isOn: boolBinding(\.keepScreenAwake))
                } footer: {
                    Text("关闭后交由系统自动锁屏，计时逻辑不变。")
                }

                Section("控制") {
                    Button("重置本次计时") { monitor.resetSession() }
                    Button("停止监控，重新选择时长", role: .destructive) {
                        dismiss()
                        monitor.stopMonitoring()
                    }
                }

                Section("如何让它关不掉") {
                    Text("设置 → 辅助功能 → 引导式访问：开启并设置密码。\n打开本 App 后连按三下侧边键进入，此时无法返回桌面、无法唤出多任务、也无法强制关闭。")
                        .font(.footnote)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func doubleBinding(_ keyPath: WritableKeyPath<GuardSettings, Double>) -> Binding<Double> {
        Binding(
            get: { monitor.settings[keyPath: keyPath] },
            set: { monitor.settings[keyPath: keyPath] = $0 }
        )
    }

    private func boolBinding(_ keyPath: WritableKeyPath<GuardSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { monitor.settings[keyPath: keyPath] },
            set: { monitor.settings[keyPath: keyPath] = $0 }
        )
    }
}
