# 律拍 · LvPai

**调音器与节拍器**　·　iOS / iPadOS 17+　·　Android 8.0+　·　A4 固定为 442 Hz　·　离线运行

练习双音时，律拍会分别告诉你两个音各自偏高还是偏低，以及它们之间的音程偏宽还是偏窄。调音器和节拍器可以一起开，切到电子乐谱或锁屏后，节拍器也能继续打拍。

**[iPhone 和 iPad 版](ios/README.md)**　·　[原生 SwiftUI 工程](ios/LvPai.xcodeproj)　·　[自动构建](https://github.com/Kyle0401/LvPai/actions/workflows/ios.yml)

**[下载 Android 安装包 v1.0.0](https://github.com/Kyle0401/LvPai/releases/download/v1.0.0/LvPai-1.0.0.apk)**　·　[版本与校验值](https://github.com/Kyle0401/LvPai/releases/tag/v1.0.0)　·　[图文使用说明](docs/guide.md)　·　[测试报告](docs/testing.md)

<p align="center">
  <img src="docs/images/home.png" width="30%" alt="调音和节拍器主界面，当前为十二平均律、4/4 拍和 80 BPM">
  <img src="docs/images/double-stop.png" width="30%" alt="双刻度显示 A4 偏低 3 音分，C♯5 偏高 5 音分">
  <img src="docs/images/interval.png" width="30%" alt="音程表盘显示大三度比纯律目标宽 8 音分">
</p>

<p align="center"><em>安卓版主界面、双刻度、音程表盘。后两张截图使用同一组模拟器合成测试音。</em></p>

## 第一次使用

1. 在 iPhone 或 iPad 上，请先[用 Xcode 安装律拍](ios/README.md)。在安卓设备上下载并打开 `LvPai-1.0.0.apk`。从 GitHub 发布页下载时，请在 **Assets** 下选择后缀为 `.apk` 的文件。
2. 点左上方的律制名称，选择调音标准。点「开启调音」，允许使用麦克风，持续演奏一个音或两个音。
3. 点速度数字输入 BPM，也可以连续点「测速」。点「开始节拍」即可跟拍，点「设置」调整拍号、重音、音色和训练方式。

仅使用节拍器时无需麦克风权限。调音时声音只在设备上实时分析，不保存、不上传。应用切到后台会释放麦克风，返回后可手动重新开启。

## 选择律制

| 律制 | 可以设置 | 练习示例 |
| --- | --- | --- |
| 十二平均律 | 无需选调 | 与同样按 A4 = 442 Hz 定音的钢琴合奏 |
| 五度相生律 | 主音 | 选 A，按纯五度调小提琴空弦 |
| 纯律 | 主音、大调或自然小调 | 在指定调性中练习音阶与和声音程 |

例如按纯五度调弦，四根弦的目标分别为 G3 196.44 Hz、D4 294.67 Hz、A4 442.00 Hz 和 E5 663.00 Hz。其他乐器也可直接使用自动音高识别。

### 怎样读双音

**每个音跟随所选律制，音程始终与纯律比较。** 「双刻度」适合判断哪个音需要调整，「音程表盘」适合观察两音之间的距离。

以截图中的 A 大调纯律为例，A4 偏低 3 音分，C♯5 偏高 5 音分。两个音分别向外偏移，大三度就比 5∶4 的目标宽了 8 音分。如果切到十二平均律，即使两个音各自都对准，大三度仍会比纯律宽约 13.7 音分。

**八度练习提示**　纯八度的谐波容易重合，尤其在高音较弱时，调音器可能只能确认一个音。可以先保持低音，再加入高音。外放拍点干扰读数时，可用耳机或将应用内节拍音量调到零，只看视觉拍点。

## 练习节奏

节拍器支持 **20～400 BPM**，可滑动调速、逐步微调、直接输入或点击测速。每拍可设强、次强、弱或静音，支持二等分、三连音、四等分、附点与反附点。音色有木鱼、电子音和机械音。

| 练习 | 设置 | 听到的效果 |
| --- | --- | --- |
| 6/8 的两个大拍 | 3+3 分组，附点四分音符 = 60 | 从「原拍」切换到「只打组首」，每小节从六响变成两响，小节仍长 2 秒 |
| 5/8 的两种重音 | 八分音符 = 120，切换 2+3 与 3+2 | 次强拍从第 3 格移到第 4 格 |
| 练习速度和内在节奏 | 80 BPM 起，每 8 小节加 4 BPM，响 4 小节、静音 4 小节 | 第 9 小节以 84 BPM 恢复发声，达到目标速度后保持 |

暂停会保留训练进度，方形停止键会结束本轮训练。锁屏时可通过系统媒体控件操作。[查看拍号与训练设置](docs/guide.md#节拍器) · [查看大屏布局](docs/images/tablet.png)

## 构建与测试

### iOS

用 Xcode 打开 `ios/LvPai.xcodeproj`，选中 `LvPai` 和一个 iPhone 或 iPad 模拟器，按 ⌘R。真机运行需要选择签名团队。核心算法测试在 `ios/` 下执行 `swift test -c release`。详见 [iOS 构建与验证](ios/README.md)。

### Android

需要 JDK 17、Android SDK Platform 35、Build Tools 35.0.1 和 Platform Tools。工程使用 Kotlin 2.0.21、Jetpack Compose、Android Gradle Plugin 8.7.3 和 Gradle Wrapper 8.10。

用 Android Studio 打开仓库根目录，或在配置好 `ANDROID_HOME` 后执行下列命令。首次构建需要联网下载依赖。

```sh
git clone https://github.com/Kyle0401/LvPai.git
cd LvPai
./gradlew testDebugUnitTest assembleDebug
```

Windows PowerShell 下把最后一行换成 `.\gradlew.bat testDebugUnitTest assembleDebug`。

- 调试 APK 位于 `app/build/outputs/apk/debug/app-debug.apk`，可以与发布版共存。
- JUnit 测试报告位于 `app/build/reports/tests/testDebugUnitTest/index.html`。
- 使用 `assembleRelease` 构建发布版。输出的 `app-release-unsigned.apk` 需要自行签名。仓库不含发布密钥。

<details>
<summary>复现双音截图和排查构建问题</summary>

仅在调试版中提供合成音测试入口。电脑连接一台已授权的测试设备后，在仓库根目录执行以下命令。

```sh
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb shell am start -n cn.lvpai.practice.debug/cn.lvpai.practice.SignalCheckActivity
```

切换双刻度与音程表盘，两种视图应显示相同的 −3、+5 和 +8 音分。正式版不含这个测试入口。

默认使用 Google Maven 和 Maven Central。下载依赖困难时可选用 `-PregionalMirror`。如果 Windows 上含非 ASCII 字符的用户目录导致 `GradleWorkerMain` 无法加载，可将工程放在英文路径，并在当前 PowerShell 窗口中执行以下命令。

```powershell
$env:GRADLE_USER_HOME = Join-Path (Get-Location) '.gradle-user-home'
.\gradlew.bat -PregionalMirror testDebugUnitTest assembleDebug
```

</details>

## Android 验证范围

Android v1.0.0 通过 11 项自动测试，已在 Android 15 和 16 模拟器中安装并启动。音准测试使用合成信号。30 组同时起音的八度中，有 2 组未识别出第二个音。实体手机的收音、实琴揉弦、蓝牙延迟和外放串音仍需实测。[查看测试条件与原始统计](docs/testing.md)

核心代码包括[律制与音程换算](app/src/main/java/cn/lvpai/practice/Tuning.kt)、[音高识别](app/src/main/java/cn/lvpai/practice/PitchEngine.kt)、[节拍与训练](app/src/main/java/cn/lvpai/practice/Rhythm.kt)和[后台播放](app/src/main/java/cn/lvpai/practice/BeatService.kt)。

## 贡献者

- **[Kyle/林俊烨](https://github.com/Kyle0401)** · 律拍开发者
- **[Codex](https://github.com/codex)** · OpenAI 编程助手，参与单音与双音切换、界面适配和自动化测试。
