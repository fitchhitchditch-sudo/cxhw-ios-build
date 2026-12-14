# 学习通作业助手 · iOS 26 原生液态玻璃版 (v2.16.0)

完整使用 **SwiftUI (iOS 26 SDK)** 重构的 iOS 原生版本，全面接入 Apple 官方原生接口与 **iOS 26 Liquid Glass（液态玻璃）** 动效引擎。

## ✨ 原生特性清单

- **iOS 26 原生液态玻璃（Liquid Glass）**
  - `GlassEffectContainer` + `.glassEffect(.regular.interactive(), in:)` + `.glassEffectID` 原生形态融合动效
  - 跟手拖拽的 **液态玻璃胶囊分段滑块**（拖动时化为高折射透明玻璃并 1.07x 弹性放大，松手弹簧归位为紫粉流光玻璃，每次跨栏触发单次清脆 Taptic Engine 震动）
  - 原生卡片展开过渡 `.matchedTransitionSource` + `.navigationTransition(.zoom)`、原生 `.contextMenu` 长按玻璃菜单与悬浮底部玻璃 Dock（`.buttonStyle(.glassProminent)` / `.buttonStyle(.glass)`）
  - **120Hz ProMotion** 原生 GPU `MeshGradient` 动态极光背景（Gemini 式丝滑无感流动）
- **全部功能 1:1 移植 + Apple 原生深度集成**
  - **系统日历（EventKit）**：直接读写 iPhone 原生系统日历（可自建/选择「学习通作业」日历），写入 `1/2/3/5` 天提前 `EKAlarm` 提醒
  - **本地通知（UserNotifications）**：计划完成时间单次提醒 + 截稿前 8 小时递进「多邻国式狂催」时间敏感通知（自动控制在 iOS 64 条上限内）
  - **本机离线 Vision OCR**：交作业证明直接调用 iPhone 神经网络引擎 `VNRecognizeTextRequest`（中英文高精度识别），无需等待外部图床/OCR 接口
  - **智能防呆与同步闭环**：同步自动识别学习通已提交作业并划掉记分；计划完成时间硬拦截 `>= 截止时间`；7 种人设评价 + 6 种毒舌提示词；左上角可爱小本子连点 5 下打开诊断日志
  - **桌面小组件（WidgetKit）**：支持小号/中号桌面卡片实时显示最近 2 条作业倒计时、评级与 AI 督促语

---

## 📦 三步免费获取可安装的 `.ipa`

由于苹果限制 `.ipa` 必须由 macOS + Xcode 26 编译，这里已经内置了免费的 **GitHub Actions 云端 Mac 打包流**（`.github/workflows/build-ipa.yml`），不需要你自己有 Mac：

1. **上传到 GitHub**
   - 在 GitHub 新建一个仓库（公开或私有均可，免费账号即可）。
   - 将整个 `学习通作业助手-iOS` 文件夹上传（确保包含隐藏目录 `.github/workflows/build-ipa.yml`）。
2. **等待云端 Mac 自动编译（约 3 分钟）**
   - 打开仓库顶部的 **Actions** 页面，点击正在运行的 **`Build iOS IPA (iOS 26 Native)`** 工作流。
   - 也可以在 Actions 里手动点 **Run workflow** 随时触发。
3. **下载 `.ipa` 并安装到 iPhone**
   - 编译完成后在页面最下方 **Artifacts** 下载 **`学习通作业助手-iOS-v2.16.0-IPA.zip`**，解压后包含两个安装包：
     - `学习通作业助手-iOS-v2.16.0.ipa`：完整版（含桌面小组件，适合 **TrollStore 巨魔 / 付费开发者证书签名** 安装）
     - `学习通作业助手-iOS-v2.16.0-无小组件兼容版.ipa`：无小组件兼容版（已剔除 App Extension，适合 **Sideloadly / AltStore / SideStore 免费个人 Apple ID 7 天自签** 直接安装，不占多余 App ID 名额）

> 提示：个人免费 Apple ID 自签时如提示无法创建专用日历或小组件权限，请在软件「设置 -> 写入日历」中选择你 iPhone 现有的系统日历（如「日历」或「家庭」）即可正常写入。
