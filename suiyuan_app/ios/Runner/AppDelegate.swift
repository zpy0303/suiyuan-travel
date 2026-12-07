import Flutter
import UIKit

// 用 canImport 包裹：某个高德 pod 尚未安装时工程仍可编译，
// 便于分阶段调试（先跑 Flutter 壳，再逐个接入高德 SDK）。
#if canImport(AMapFoundationKit)
import AMapFoundationKit
#endif
#if canImport(MAMapKit)
import MAMapKit
#endif
#if canImport(AMapLocationKit)
import AMapLocationKit
#endif
#if canImport(AMapSearchKit)
import AMapSearchKit
#endif

/// iOS 端入口，遵循 Flutter 3.4x 的 UIScene + 隐式引擎桥接结构。
///
/// 注意：新版模板使用 @main + FlutterImplicitEngineDelegate，
/// 插件注册必须放在 didInitializeImplicitFlutterEngine 里并用
/// engineBridge.pluginRegistry；沿用旧的 register(with: self) 会导致插件不生效。
///
/// 高德地图 / 定位 / 搜索 SDK 自 8.1.0 / 2.8.0 起，必须在任何 SDK 对象
/// 实例化之前调用各自的隐私合规类方法，否则 MAMapView 返回 nil（地图白屏）、
/// 定位无回调。这里在原生启动阶段提前补一次，与 Dart 侧设置形成双保险。
/// 正式上架前：把 configureAMapPrivacy() 改成用户同意隐私政策后再调用。
@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    configureAMapPrivacy()
    configureAMapKey()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }

  private func configureAMapPrivacy() {
    #if canImport(MAMapKit)
    MAMapView.updatePrivacyShow(
      AMapPrivacyShowStatus.didShow,
      privacyInfo: AMapPrivacyInfoStatus.didContain)
    MAMapView.updatePrivacyAgree(AMapPrivacyAgreeStatus.didAgree)
    #endif

    #if canImport(AMapLocationKit)
    AMapLocationManager.updatePrivacyShow(
      AMapPrivacyShowStatus.didShow,
      privacyInfo: AMapPrivacyInfoStatus.didContain)
    AMapLocationManager.updatePrivacyAgree(AMapPrivacyAgreeStatus.didAgree)
    #endif

    #if canImport(AMapSearchKit)
    AMapSearchAPI.updatePrivacyShow(
      AMapPrivacyShowStatus.didShow,
      privacyInfo: AMapPrivacyInfoStatus.didContain)
    AMapSearchAPI.updatePrivacyAgree(AMapPrivacyAgreeStatus.didAgree)
    #endif
  }

  private func configureAMapKey() {
    #if canImport(AMapFoundationKit)
    // Key 从 Info.plist 读取，可用 xcconfig / --dart-define 生成，避免硬编码进仓库。
    // 与 Bundle ID com.suiyuan.travel 绑定的 Key 才有效。
    let key = Bundle.main.object(forInfoDictionaryKey: "AMAPIOSKey") as? String
    AMapServices.shared().apiKey = key ?? "YOUR_AMAP_IOS_KEY"
    #endif
  }
}
