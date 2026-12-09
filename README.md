<img width="1850" height="344" alt="image" src="https://github.com/user-attachments/assets/b785af54-3ec6-48ba-ad21-8fbf5c336cfb" /># USB 定位

在 Mac 上搜索地址，通过 USB 为自己的 iPhone 设置单点模拟位置。用完可以恢复真实定位。

## 下载

解压 ZIP 后打开 `USBLocation-1.1.app`。此下载包适用于 Apple 芯片 Mac。 [下载 USBLocation-1.1.zip](https://github.com/MaLianLaoNanRen/usb-location/releases/download/v1.1/USBLocation-1.1.zip) · [版本说明](https://github.com/MaLianLaoNanRen/usb-location/releases/tag/v1.1)

应用使用临时签名，未经 Apple 公证。首次打开时，macOS 可能要求手动确认，到“设置-隐私与安全”里点“仍要打开”。 [Apple 支持说明](https://support.apple.com/en-us/102445)

## 使用条件

- Mac 需要安装完整 Xcode，并使用支持真机定位的 `devicectl`。v1.1 使用 Xcode 27.2 构建。在终端运行 `xcrun devicectl device simulate location --help` 可确认当前工具提供该命令。
- 用数据线连接并解锁 iPhone。首次连接时选择「信任」，并在 iPhone 的「设置」→「隐私与安全性」中启用开发者模式。 [Apple 开发者模式说明](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
- Mac 需要联网才能搜索地址和加载地图。

## 使用方法

1. 打开「USB 定位」，点「检测设备」。连接多台 iPhone 时，从下拉菜单选择要设置的设备。
2. 输入地址并搜索。在结果列表中选择目的地，核对地图标记，再点「设置位置」。
3. 在 iPhone 的地图 App 中查看当前位置。用完点「恢复真实定位」，清除模拟位置。

对于识别为中国大陆的搜索结果，v1.1 会把 GCJ-02 地图坐标转换为 WGS-84 后发送给 iPhone。地图左上角的「地图」和「发送」分别显示搜索结果的坐标和实际下发的坐标。

## 从源码运行

用 Xcode 打开 `USBLocation.xcodeproj`，选择 `USBLocation` scheme 和 `My Mac`，按 `⌘R` 运行。项目使用 SwiftUI、MapKit 和 Xcode 自带的 `devicectl`。
