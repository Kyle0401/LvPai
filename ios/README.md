# 律拍 · iPhone 与 iPad

原生 SwiftUI 调音器和节拍器，适用于 iOS / iPadOS 17 及以上。固定 A4 = 442 Hz。无需登录或联网，无第三方运行时依赖。开发者为 Kyle/林俊烨。

<p align="center">
  <img src="Screenshots/home.png" width="30%" alt="律拍 iPhone 主界面">
  <img src="Screenshots/double-stop.png" width="30%" alt="A4 偏低 3 音分，C♯5 偏高 5 音分">
  <img src="Screenshots/interval.png" width="30%" alt="大三度相对纯律偏宽 8 音分">
</p>

截图来自 iPhone 17 Pro 模拟器，双音示例使用合成信号。[查看渐进提速与静音训练](Screenshots/training.png)

## 在 Mac 上试用

项目支持 Mac Catalyst。Mac 版窗口可以自由调整大小，宽屏会自动并排显示调音和节拍器，窄窗口会改为上下布局。最大化窗口时内容保持可读宽度，不会把面板无限拉高。

安装 Xcode，首次启动时安装 iOS 模拟器运行时。双击本目录中的 `Run-iPhone.command`，也可以打开 [LvPai.xcodeproj](LvPai.xcodeproj)，选中 **LvPai** 和一个 iPhone 或 iPad 模拟器，按 ⌘R。

要在没有乐器和麦克风的情况下核对双音表盘，在本目录中运行以下命令。测试入口仅在 Debug 构建中启用，不覆盖练习设置。

```sh
./Run-iPhone.command -signal-check
./Run-iPhone.command -signal-check -interval
```

调试版会在内存中生成同一组测试信号并送入音高分析器。双刻度显示 A4 偏低 3.0 音分、C♯5 偏高 5.0 音分。切换到音程表盘，大三度相对纯律 5∶4 偏宽 8.0 音分。正常启动默认使用「单音」识别，调音面板底部可以手动切换到「双音」。

## 在自己的 iPhone 或 iPad 上运行

1. 在 Xcode → Settings → Apple Accounts 中登录自己的 Apple 账户。使用免费账户时，确认 Teams 下出现 Personal Team。若团队列表为空，可先在 [Apple 开发者账户](https://developer.apple.com/account/) 检查是否需要完成注册和确认协议，再回到 Xcode 刷新。
2. 用数据线连接设备并解锁，按提示信任 Mac。要运行开发版，请在设备的「设置 → 隐私与安全性 → 开发者模式」中打开开关，按提示重启并再次确认。[Apple 开发者模式说明](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
3. 打开 [LvPai.xcodeproj](LvPai.xcodeproj)，选择蓝色项目图标 → TARGETS → LvPai → Signing & Capabilities。勾选自动签名，选择自己的 Team。项目默认标识符为 `cn.lvpai.practice`，若已被占用可改为自己唯一的标识符。请在两台设备上沿用同一标识符。
4. 顶部运行目标选择已连接的真机，按 ⌘R。另一台设备重复这一步。使用节拍器不申请录音权限，点「开启调音」时再允许麦克风。

免费个人团队的预置描述文件在签发 7 天后过期。届时连接设备，使用原团队和标识符重新构建安装即可，无需先删除 App。详见 [Apple 开发者账户概览](https://developer.apple.com/cn/help/account/basics/about-your-developer-account/)。仓库不含证书、私钥或签名描述文件。

## 练习

- **调单音**　点左上角切换十二平均律、五度相生律或纯律。后两种可选主音，纯律还能选大调或自然小调。实测频率和目标频率显示在指针下方。
- **练双音**　双刻度分别比较两个音与所选律制的目标。音程表盘按纯律比较两音的频率比。三全音同时列出增四度和减五度两种参照。纯八度可能只识别到低音，可先保持低音再加入上方音。
- **练节拍**　速度范围 20～400 BPM。点击数字输入，或使用滑块、加减键和「测速」。点拍格切换强、次强、弱、静音。设置里可以自定 1～32 拍、分母、重音分组、计速单位、7 种细分模式、3 种音色和音量。
- **练内在节奏**　在「训练」中组合渐进提速、交替静音和隐藏拍点。暂停保留进度，方形停止键重置进度。音量为零时只看视觉拍点。
- **同时使用**　调音与节拍器可独立启停。外放会影响收音，必要时使用耳机或降低节拍音量。退到后台时释放麦克风，节拍通过系统后台音频会话继续运行。回到前台要手动开启调音。
- **隐私**　麦克风只用于本机实时分析，不保存或上传音频。仅将律制、显示模式和节拍设置保存在设备的 UserDefaults 中。

## 复测

以下命令从本目录执行。构建 iOS 目标需要完整 Xcode，命令中的 `CODE_SIGNING_ALLOWED=NO` 只用于编译验证。

```sh
swift test -c release
xcodebuild -project LvPai.xcodeproj -scheme LvPai -configuration Debug \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project LvPai.xcodeproj -scheme LvPai -configuration Release \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

在 Xcode 中选择 iPhone 模拟器后按 ⌘U 可运行 [界面测试](UITests/LvPaiUITests.swift)。[GitHub Actions](https://github.com/Kyle0401/LvPai/actions/workflows/ios.yml) 会运行 Swift 测试、模拟器与设备目标构建以及界面测试。

### 离线测试结果

[源码测试](Tests)与应用共同编译 [Core](LvPai/Core) 中的同一份实现。音高用已知频率的合成信号验证。每组持续 2 秒，每 20 毫秒分析一次，统计中间 75 帧。单音要求偏差不超过 2 音分且无第二音误报，双音要求两个音及音程的偏差均不超过 5 音分。

| 检查 | 结果 |
| --- | --- |
| 3 种律制、18 种主音拼写、两种调式参数、MIDI 24～108 | 9,180 组映射通过 |
| 单音 C1～C8 | 6,375 / 6,375 帧 |
| 三度、五度、六度，150 组 | 11,250 / 11,250 帧 |
| 混合音色，30 组 | 2,250 / 2,250 帧 |
| 同时起音的八度，30 组 | 2,085 / 2,250 帧，2 组没有连续 3 帧合格 |
| 44.1、48 kHz，20、137、400 BPM，十分钟三连音 | 最大排拍误差约 0.4964 个采样帧 |
| 32 种分子、6 种分母、7 种细分 | 1,344 种组合的小节时长符合预期 |
| 3 种音色单独输入及叠加双音 | 单独输入 750 帧无音高误报，叠加双音后各 238 / 238 帧合格 |
| AVAudioPCMBuffer 变长分块与重采样 | 16、44.1、48、96 kHz 均识别出 442 Hz 与 663 Hz |
| AVAudioEngine 离线输出 | 中途重新连接后仍按 120 BPM 保持拍点位置 |

模拟器和数字信号无法验证实体设备的声学表现。用真机复测时，建议检查实琴、蓝牙耳机、外放串音、锁屏播放和控制中心操作、电话中断及拔出耳机后的暂停行为。
