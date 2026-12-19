import Foundation
import JZDomain
#if canImport(UIKit)
import UIKit
#endif

/// 设备信息（导出诊断用，FR-MULTI-004 / FR-DATA-007）：只采集机型与系统版本。
///
/// 机型取 `utsname.machine`（如 `iPhone15,2`）；`UIDevice.current.model` 只给 "iPhone"，作显示名。
/// 不采集设备名：那是用户自定义字段，导出物只进本机文件，不应带隐私（K9）。
public struct DeviceInfoLive: DeviceInfoReading {
    public init() {}

    public func deviceInfo() async -> DeviceInfo {
        #if canImport(UIKit)
        // UIKit 读取统一放主线程：新版 SDK 把 UIDevice 标成主 actor 隔离时这里不用改。
        return await MainActor.run {
            let device = UIDevice.current
            return DeviceInfo(modelIdentifier: Self.machineIdentifier(),
                              modelName: device.model,
                              systemName: device.systemName,
                              systemVersion: device.systemVersion)
        }
        #else
        // 非 Apple 平台占位（本包只在 Xcode 编；保留分支只为 Linux 源码检查能过）。
        let placeholder = "unavailable"
        return DeviceInfo(modelIdentifier: placeholder,
                          modelName: placeholder,
                          systemName: placeholder,
                          systemVersion: placeholder)
        #endif
    }

    #if canImport(UIKit)
    /// 机器码（如 `iPhone15,2`）；`uname` 失败或为空时退回 `"unknown"`，不编造型号。
    private static func machineIdentifier() -> String {
        var info = utsname()
        guard uname(&info) == 0 else { return "unknown" }
        let machine = withUnsafeBytes(of: &info.machine) { raw -> String in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        return machine.isEmpty ? "unknown" : machine
    }
    #endif
}
