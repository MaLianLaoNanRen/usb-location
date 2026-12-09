在 Mac 上搜索地址，通过 USB 为自己的 iPhone 设置单点模拟位置。用完可以恢复真实定位。

## 下载

解压 ZIP 后打开 `USBLocation-1.1.app`。此下载包适用于 Apple 芯片 Mac。 [下载 USBLocation-1.1.zip](https://github.com/MaLianLaoNanRen/usb-location/releases/download/v1.1/USBLocation-1.1.zip) · [版本说明](https://github.com/MaLianLaoNanRen/usb-location/releases/tag/v1.1)

应用使用临时签名，未经 Apple 公证。首次打开时，macOS 可能要求手动确认，到“设置-隐私与安全”里点“仍要打开”。 [Apple 支持说明](https://support.apple.com/en-us/102445)

## 使用条件

- Mac 需要完整 Xcode，建议使用已确认提供真机定位命令的 Xcode 27.2。Xcode 27.2 要求 macOS Tahoe 26.6 或更新版本。 [Xcode 27.2 发布说明](https://developer.apple.com/documentation/xcode-release-notes/xcode-27_2-release-notes)
- 用数据线连接并解锁 iPhone。首次连接时选择「信任」，并在 iPhone 的「设置」→「隐私与安全性」中启用开发者模式。 [Apple 开发者模式说明](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
- Mac 需要联网才能搜索地址和加载地图。

## 使用方法

1. 打开「USB 定位」，点「检测设备」。连接多台 iPhone 时，从下拉菜单选择要设置的设备。
2. 输入地址并搜索。在结果列表中选择目的地，核对地图标记，再点「设置位置」。
3. 在 iPhone 的地图 App 中查看当前位置。用完点「恢复真实定位」，清除模拟位置。

对于识别为中国大陆的搜索结果，v1.1 会把 GCJ-02 地图坐标转换为 WGS-84 后发送给 iPhone。地图左上角的「地图」和「发送」分别显示搜索结果的坐标和实际下发的坐标。

## 找不到支持 USB 定位的 Xcode

从 v1.1.1 起，应用会检查 Xcode 是否支持设置和清除真机定位。当前工具不支持时，应用会从已安装的 Xcode 中选用兼容版本。

如果手上的 v1.1 提示 `Unknown option '--device'`，或新版提示找不到兼容 Xcode，请打开 Xcode 27.2 完成首次设置。继续使用 v1.1 时，在 Xcode 的「设置」→「位置」中把「命令行工具」切换到兼容版本。 [Apple 命令行工具设置](https://developer.apple.com/documentation/xcode/configuring-command-line-tools-settings)

## 从源码运行

用 Xcode 打开 `USBLocation.xcodeproj`，选择 `USBLocation` scheme 和 `My Mac`，按 `⌘R` 运行。项目使用 SwiftUI、MapKit 和 Xcode 自带的 `devicectl`。
