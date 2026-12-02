//
//  UsageMonitor.swift
//  ScreenGuard
//
//  计时内核：用「墙钟时间」而不是累加计时器，
//  所以退到后台、被系统回收、重启 App 都不会丢失连续亮屏时长。
//

import Foundation
import Combine
import SwiftUI
import UIKit

// MARK: - 可调参数

struct GuardSettings: Codable, Equatable {
    /// 连续亮屏多久后开始弹字幕（分钟）
    var thresholdMinutes: Double = 45
    /// 字幕从最小放大到「铺满屏幕」需要多久（分钟）
    var growMinutes: Double = 10
    /// 熄屏超过多久才算「真正休息」并重置（分钟）
    var resetMinutes: Double = 10
    /// 前台时是否阻止自动锁屏
    var keepScreenAwake: Bool = true
}

// MARK: - 持久化

final class StateStore {

    enum Key: String {
        case sessionStart
        case screenOffAt
        case heartbeat
        case settings
        case isRunning
    }

    private let defaults = UserDefaults.standard

    func loadSettings() -> GuardSettings {
        guard let data = defaults.data(forKey: Key.settings.rawValue),
              let value = try? JSONDecoder().decode(GuardSettings.self, from: data)
        else { return GuardSettings() }
        return value
    }

    func save(_ settings: GuardSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Key.settings.rawValue)
    }

    func loadDate(_ key: Key) -> Date? {
        defaults.object(forKey: key.rawValue) as? Date
    }

    func saveDate(_ date: Date?, _ key: Key) {
        if let date {
            defaults.set(date, forKey: key.rawValue)
        } else {
            defaults.removeObject(forKey: key.rawValue)
        }
    }

    func loadBool(_ key: Key) -> Bool {
        defaults.bool(forKey: key.rawValue)
    }

    func saveBool(_ value: Bool, _ key: Key) {
        defaults.set(value, forKey: key.rawValue)
    }
}

// MARK: - 计时器

final class UsageMonitor: ObservableObject {

    @Published private(set) var now = Date()
    @Published private(set) var sessionStart: Date?
    @Published private(set) var screenOffAt: Date?
    /// 是否已进入监控状态（未进入时显示时长选择界面）
    @Published private(set) var isRunning = false

    @Published var settings: GuardSettings {
        didSet {
            guard oldValue != settings else { return }
            store.save(settings)
            applyIdleTimer()
        }
    }

    private let store = StateStore()
    private var ticker: AnyCancellable?
    private var lastHeartbeat: Date?
    private var isActive = true

    // MARK: 生命周期

    init() {
        settings = store.loadSettings()
        sessionStart = store.loadDate(.sessionStart)
        screenOffAt = store.loadDate(.screenOffAt)
        lastHeartbeat = store.loadDate(.heartbeat)
        isRunning = store.loadBool(.isRunning) && sessionStart != nil

        registerNotifications()
        bootstrap()
    }

    func activate() {
        isActive = true
        if isRunning { startTicker() }
        applyIdleTimer()
    }

    func scenePhaseChanged(_ phase: ScenePhase) {
        guard isRunning else { return }
        switch phase {
        case .active:
            isActive = true
            markScreenOn(Date())
            applyIdleTimer()
        case .background:
            isActive = false
            // 退到后台 = 屏幕已熄（本 App 是全屏常驻形态）
            markScreenOff(Date())
            applyIdleTimer()
        default:
            break
        }
    }

    // MARK: 开始 / 停止

    /// 由「选择时长」界面调用：设定阈值并从此刻开始计时
    func startMonitoring(minutes: Double) {
        settings.thresholdMinutes = max(1, minutes)
        sessionStart = Date()
        screenOffAt = nil
        lastHeartbeat = Date()
        now = Date()
        isRunning = true
        store.saveBool(true, .isRunning)
        persist()
        startTicker()
        applyIdleTimer()
    }

    func stopMonitoring() {
        isRunning = false
        sessionStart = nil
        screenOffAt = nil
        ticker?.cancel()
        ticker = nil
        store.saveBool(false, .isRunning)
        persist()
        applyIdleTimer()
    }

    // MARK: 事件

    private func registerNotifications() {
        let center = NotificationCenter.default
        // 设备上锁 / 解锁：比 scenePhase 更准确地区分「熄屏」和「切换 App」
        center.addObserver(self,
                           selector: #selector(handleLock),
                           name: UIApplication.protectedDataWillBecomeUnavailableNotification,
                           object: nil)
        center.addObserver(self,
                           selector: #selector(handleUnlock),
                           name: UIApplication.protectedDataDidBecomeAvailableNotification,
                           object: nil)
    }

    @objc private func handleLock() {
        markScreenOff(Date())
    }

    @objc private func handleUnlock() {
        markScreenOn(Date())
    }

    private func bootstrap() {
        let t = Date()
        guard isRunning else {
            now = t
            return
        }

        // 若 App 很久没运行（被杀 / 关机），把这段空白视为一次超时熄屏
        if screenOffAt == nil,
           sessionStart != nil,
           let beat = lastHeartbeat,
           t.timeIntervalSince(beat) >= resetInterval {
            sessionStart = t
        }

        if sessionStart == nil { sessionStart = t }

        lastHeartbeat = t
        persist()
        now = t
    }

    private func startTicker() {
        guard ticker == nil else { return }
        ticker = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] date in
                guard let self else { return }
                self.now = date
                self.heartbeat(date)
            }
    }

    private func heartbeat(_ date: Date) {
        // 每 5 秒落盘一次，避免频繁写 UserDefaults
        if let last = lastHeartbeat, date.timeIntervalSince(last) < 5 { return }
        lastHeartbeat = date
        persist()
    }

    private func markScreenOff(_ date: Date) {
        guard screenOffAt == nil else { return }
        screenOffAt = date
        lastHeartbeat = date
        now = date
        persist()
    }

    private func markScreenOn(_ date: Date) {
        if let off = screenOffAt {
            // 熄屏时长不足重置阈值 → 计时继续；超过 → 从头开始
            if date.timeIntervalSince(off) >= resetInterval {
                sessionStart = date
            }
            screenOffAt = nil
        } else if sessionStart == nil {
            sessionStart = date
        }
        lastHeartbeat = date
        now = date
        persist()
    }

    private func persist() {
        store.saveDate(sessionStart, .sessionStart)
        store.saveDate(screenOffAt, .screenOffAt)
        store.saveDate(lastHeartbeat, .heartbeat)
    }

    private func applyIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = isRunning && settings.keepScreenAwake && isActive
    }

    // MARK: 读数

    private var resetInterval: TimeInterval { max(1, settings.resetMinutes) * 60 }

    var elapsed: TimeInterval {
        guard let start = sessionStart else { return 0 }
        let end = screenOffAt ?? now
        return max(0, end.timeIntervalSince(start))
    }

    var elapsedMinutes: Int { Int(elapsed / 60) }

    private var threshold: TimeInterval { max(1, settings.thresholdMinutes) * 60 }

    var isAlerting: Bool { elapsed >= threshold }

    var captionText: String { "您已使用 \(max(1, elapsedMinutes)) 分钟了" }

    /// 0 → 最小字号；1 → 铺满屏幕
    var fillProgress: Double {
        guard isAlerting else { return 0 }
        let grow = max(1, settings.growMinutes) * 60
        return min(1, max(0, (elapsed - threshold) / grow))
    }

    func resetSession() {
        sessionStart = Date()
        screenOffAt = nil
        lastHeartbeat = Date()
        now = Date()
        persist()
    }
}
