# CarDeck

[English](README.md)


CarDeck 是给长安 UNI-Z 插混写的一个 iOS 客户端：从官方车云接口读实时车况，按单手能操作的方式排出来，再把控车指令发回去。界面是 HTML/CSS/JS，跑在 `WKWebView` 里；网络、凭据、轮询、扩展这些是原生的。

只给自己的车用，没上架，和长安没有关系。

| | |
|---|---|
| 版本 | 1.22.0 (64) |
| Bundle ID | `com.dream.carddeck` |
| 主 App | iOS 15.0+ |
| 实时活动 | iOS 16.1+ |
| 小组件 | iOS 17.0+ |
| 语言 | Objective-C、少量 Swift、HTML/CSS/JS |

## 能做什么

五个板块：**概览、车况、控车、能耗与电池、我的**。底部悬浮胶囊切换，每页都是独立的一套卡片、图表和弹层。

**概览**先给续航：一个大的综合数字，下面是纯电/燃油的分段条，再往下是 SOC、剩余电量、油量、112 节电池图、五个快捷控车、胎压和油耗。充电时数字变绿，主视觉换成功率、电量和预计充满时间。

**车况**管车身和底盘：门窗、尾门、天窗、灯光、座椅加热、空调、12V 电瓶、ABS/ESP、保养里程、故障计数。接口返回的 241 个原始字段做了中英映射，分十类，能搜索——数值看着不对时，直接翻原始回报。

**控车**负责下发：车锁、尾门、四窗、天窗、空调（开关、温度带、模式、风量、除霜、季节预设）、充电口、鸣笛、闪灯、寻车，支持的车还有启停发动机。每个动作先乐观更新：键立刻变色、右上角呼吸点提示处理中，车端拒绝就回滚。

**能耗与电池**管电耗、剩余能量折价、充电记录和最近七天的行程。云端没有行程接口，行程是 App 在本机按位置、SOC、总里程的快照归并出来的。

**我的**放外观（六套主题、浅色/深色/跟随系统、主页面和底栏的背景透明度、动效开关）、实时活动和小组件设置、连接与凭据、诊断、字段映射、自检。

## 扩展

**实时活动**（SwiftUI + ActivityKit）在充电时出现在锁屏和灵动岛，显示功率、电量、剩余续航、预计充满、电压、电流、电池温度。12 个字段可以单独开关，其中 6 项同时进锁屏。有一个 30 秒的预览按钮，不用真等充电就能看排版。


**小组件**（WidgetKit）三种尺寸：小号给续航、电量和 3 个动作；中号加进油量、能量和车内温度，4 个动作；大号铺 12 个动作。组件走和 App 同一套指令层，直接和车通信，按时间线刷新。

**App Intents / Siri** 放了 10 条快捷指令——锁车、解锁、开关空调、尾门、车窗、鸣笛、寻车、查状态——不用打开 App 就能从 Siri、聚焦和快捷指令触发。

## 结构

```
web/index.html            界面：布局、图表、弹层、过渡
        ↕ JS 桥（postMessage / WKScriptMessageHandler）
CarDeckWebVC.m            承载网页、注入状态、转发指令
        ↕
UZStore / UZVehicleStatus 轮询、合并、归一化 car/data
CCAPI / CCSession         HTTP、登录、刷新 token、Keychain
CCControl                 指令下发与结果回调
        ↕
LiveActivity/ Widget/ Shared/   扩展、App Intents、共用配置
```

网页只负责呈现。它显示的每个值都是原生推过去的 JSON，点每个按钮都发消息回原生。这样原生侧能单独测，改排版也不用重新编译 App。

`UZFieldMap` 是那本 241 字段的字典：原始 key、中文名、单位、分类、格式化规则。没上报的字段显示破折号，不用 0 顶替，免得"没数据"看起来像"读到了 0"。

## 环境

- Xcode 16 以上，配 `xcodegen`
- `xcodegen`（`brew install xcodegen`）
- 本机脚本需要 Alpine clang、`ld64.lld`、`ldid` 和一份 iPhoneOS SDK
- 装到设备上需要越狱/TrollStore，或者自己的签名证书

## 构建

### GitHub Actions

`.github/workflows/build.yml` 在 GitHub 托管的 macOS runner 上跑。先执行 `tests/` 里的 Swift 契约检查，生成 Xcode 工程，关掉签名编译主 App 和两个扩展，把 `Payload/` 打成 `CarDeck-unsigned.ipa`，作为 `CarDeck-unsigned` artifact 上传。推 `main` 自动触发，其它分支要手动 `workflow_dispatch`。

### 本机

```sh
sh build.sh release     # 或者 sh build.sh、sh build.sh clean-release
```

脚本用预编译头、按文件的对象缓存和并行编译。开发用 `-O0`，release 用 `-O1`。`SDK=` 指到你自己的 iPhoneOS SDK，默认路径因机器而异。产物是未签名的 `.app` 和 IPA，链接 `UIKit`、`WebKit`、`MapKit`、`CoreLocation`、`Security`、`ActivityKit`、`WidgetKit`。

## 安装

IPA 未签名，用自己的证书重签，或者走 TrollStore / AltStore。第一次打开进「我的 → 连接与凭据」登录，token 存 Keychain，通过 App Group 共享给扩展。

## 数据与隐私

- 仓库里没有账号、密码、token 和真实车架号，演示数据用合成 VIN
- 凭据只存 Keychain 和 App Group，不落 `NSUserDefaults`，也不进网页层
- 请求从设备直接发到官方服务，没有中转服务器，没有统计 SDK，没有第三方追踪
- 日志只在本机，写之前会把 token 打码

## 目录

```
main.m                     入口、场景装配
CCAPI.m / CCSession.m      车云接口与会话
CCControl.m                指令下发
UZStore.m                  轮询、缓存、新鲜度
UZVehicleStatus.m          241 字段的类型化模型
UZ*ViewController.m        五个板块的容器
CarDeckWebVC.m             网页宿主、桥、快照注入
web/index.html             整个界面
UZFieldMap.m               字段字典与格式化
LiveActivity/              ActivityKit 扩展（SwiftUI）
Widget/                    WidgetKit 扩展
Shared/                    动作、Intents、遥测、设计 token
tests/                     Swift 契约检查和一个 JS 测试
project.yml                XcodeGen 工程定义
build.sh                   本机编译与打包
docs/ preview/             设计说明、海报、参考截图
```

## 分支

`main` 是 1.22.0 的源码。开发快照放在版本分支上（`v1.8.5` 到 `v1.22.0`），每个分支是那个节点的独立构建。1.8.4 之前的历史在清凭据时删掉了，所以 `main` 从一份脱敏过的 1.8.4 基线开始。

## 已知限制

- 少数指令（熄火、下电）没在真车上验证过，命令字符串对得上官方库，端到端没跑
- 后台刷新靠前台轮询、`BGProcessingTask` 和小组件时间线。没接 APNs，插枪后如果 App 一次都没打开，实时活动不会自己冒出来
- 地图快照、锁屏排版、灵动岛展开效果依赖设备渲染，代码路径查过，每台机器的观感不保证
- 云端不提供行程历史，七日图表只统计 App 自己观察到的行程
- 网页按一个手机尺寸调的，不是通用响应式布局

## 免责

个人项目，放出来给同样折腾自己车的人参考。用它做的任何操作自己承担后果，尤其是会动车、改状态的指令。和长安汽车无关，也不受其支持。
