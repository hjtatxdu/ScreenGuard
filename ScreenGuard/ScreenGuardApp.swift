//
//  ScreenGuardApp.swift
//  ScreenGuard
//
//  连续亮屏计时 + 阶梯式字幕提醒（iOS 16+）
//

import SwiftUI

@main
struct ScreenGuardApp: App {

    @StateObject private var monitor = UsageMonitor()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(monitor)
                .onAppear { monitor.activate() }
                .onChange(of: scenePhase) { phase in
                    monitor.scenePhaseChanged(phase)
                }
        }
    }
}
