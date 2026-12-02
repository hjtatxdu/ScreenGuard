# ScreenGuard · 连续亮屏守护（iOS 16+）

一个全屏常驻的计时 App：连续亮屏到设定分钟数后，屏幕正中浮出字幕「您已使用 n 分钟了」；
如果之后屏幕一直不熄，字幕会在 10 分钟内持续放大，直到铺满整屏；只有熄屏超过 10 分钟，计时才归零并回到起始界面。

---

## 一、先说清楚：哪些需求 iOS 能实现，哪些不能

| 需求 | 可行性 | 说明 |
| --- | --- | --- |
| 记录连续亮屏时长、自定义多少分钟后提示、字号递增、熄屏 10 分钟才重置 | ✅ 可以 | 本工程已实现，重启 App 不丢数据 |
| 打开后「在后台运行」 | ❌ 不行 | iOS 没有后台常驻权限，退到后台几秒到几分钟就会被挂起 |
| 在别的 App 之上悬浮字幕 | ❌ 不行 | iOS 不提供系统级悬浮窗，只能在自己 App 的界面里画 |
| 在任务管理器里划不掉 | ❌ 第三方 App 无此权限 | ✅ 用「引导式访问」或 MDM 单应用模式，效果等价 |

所以本工程采用唯一能落地的形态：App 自己就是那个全屏界面（kiosk），
配合系统「引导式访问」把设备锁在这个 App 里 —— 不能退出、不能进多任务、不能强行划掉。

---

## 二、使用流程

1. 启动后先进入**时长选择页**：滚轮选 1–180 分钟，或用 15 / 25 / 30 / 45 / 60 / 90 的快捷按钮。
2. 点「开始监控」，从这一刻开始计时，界面进入黑底待机，底部一行小字显示已连续亮屏多少分钟。
3. 到达设定时长 → 居中显示「您已使用 n 分钟了」，并在 `放大时长`（默认 10 分钟）内线性放大到铺满屏宽，背景渐变为暗红。
4. 熄屏不足 10 分钟：解锁后接着算；熄屏满 10 分钟：解锁瞬间归零，回到待机。
5. **长按屏幕 2 秒**进入设置：改提示阈值、放大时长、重置阈值、是否阻止自动锁屏，或停止监控重新选时长。

上次的时长与运行状态会被记住，重开 App 直接进入监控（防止杀进程绕过）。

---

## 三、用 GitHub Actions 编译成 IPA

仓库已经带好 `.github/workflows/build-ipa.yml`，推到 GitHub 后自动产出未签名 IPA。

```bash
# 1. 在 GitHub 上新建一个空仓库（不要勾选 README）
# 2. 推代码
cd ScreenGuard
git init
git add .
git commit -m "ScreenGuard: continuous screen-on guard"
git branch -M main
git remote add origin https://github.com/<你的用户名>/ScreenGuard.git
git push -u origin main
```

推送后 Actions 自动开始：
- 用 `macos-15` 跑 `xcodebuild build`，`CODE_SIGNING_ALLOWED=NO` 关闭签名；
- 把 `ScreenGuard.app` 打进 `Payload/`，压成 `ScreenGuard.ipa`；
- 上传为 Artifact（Actions 页面底部的 `ScreenGuard-ipa`）；
- 同时发布到 Releases 的 `latest` 标签，方便直接用链接下载。

也可以手动触发：`Actions → Build IPA → Run workflow`。

### 装到手机上

- **TrollStore / 巨魔**：IPA 未签名可直接安装，无 7 天限制。
- **AltStore / Sideloadly / 爱思助手**：用你自己的 Apple ID 重签后安装，免费账号 7 天需重签一次。
- 未签名的 IPA 不能直接双击安装，必须先签名（或用 TrollStore）。

### 想直接拿到可装的 IPA

在仓库 Secrets 里配好 `BUILD_CERTIFICATE_BASE64`、`P12_PASSWORD`、`PROVISIONING_PROFILE_BASE64`、
`TEAM_ID`，我可以把 workflow 改成「有证书就签、没证书就不签」的双分支版本。

---

## 四、用 Xcode 本地编译（可选）

1. Xcode 14.0+ 打开 `ScreenGuard.xcodeproj`。
2. `Signing & Capabilities` 选自己的 Team，把 Bundle ID 从 `com.example.ScreenGuard` 改成唯一的。
3. 真机 ⌘R；首次安装后到 `设置 → 通用 → VPN 与设备管理` 信任证书。

模拟器也能跑，但锁屏/解锁通知在模拟器上不可靠，请以真机为准。

---

## 五、让它「关不掉」：引导式访问

1. `设置 → 辅助功能 → 引导式访问` 打开，设密码。
2. 打开 ScreenGuard，**连按三下侧边键** 进入。
3. 之后返回桌面、上滑多任务、切换 App 全部失效，App 无法被划掉。
4. 退出必须三击 + 密码。侧边键关机是物理限制，任何软件都拦不住。

> 更彻底：受监督设备 + Apple Configurator 2 / MDM 的 **Single App Mode**，开机自动进入本 App，用户完全无法退出。

---

## 六、实现要点

- **计时用墙钟差值**（`Date`），不是定时器累加：退后台、被回收、重启都不丢进度。
- **熄屏判定**：`protectedDataDidBecomeUnavailable`（上锁）+ `scenePhase == .background`，先到者为准。
- **熄屏 < 10 分钟**：计时不中断；**≥ 10 分钟**：解锁时 `sessionStart` 重置。
- **字号放大**：二分法实测 `NSString.boundingRect`，求出「刚好铺满可用宽度」的字号，任何 n 位数都不会溢出。
- 参数集中在 `UsageMonitor.swift` 的 `GuardSettings`：45 / 10 / 10。

## 七、文件结构

```
ScreenGuard/
├── .github/workflows/build-ipa.yml   # 云端编译出未签名 IPA
├── ScreenGuard.xcodeproj
└── ScreenGuard/
    ├── ScreenGuardApp.swift
    ├── SetupView.swift               # 时长选择页
    ├── ContentView.swift             # 监控界面、字号放大、设置页
    ├── UsageMonitor.swift            # 计时内核 + 持久化
    └── Assets.xcassets
```

---

## 八、已知边界

- 无法观测「用户在其他 App 里亮屏」的时长。
- 侧边键关机、DFU 恢复无法被任何 App 阻止。
- 「防退出 + 计时监督」类 App 上架 App Store 有 2.5.1 / 4.2 拒审风险，建议自用或企业内部分发。
- 删除重装会清空 `UserDefaults`，这一点无法规避。
- 若要在系统层面盖住别的 App，只能走 Screen Time API（FamilyControls + DeviceActivity + Shield），需要 Apple 单独批 entitlement，且遮罩版式固定、不能字号递增。
