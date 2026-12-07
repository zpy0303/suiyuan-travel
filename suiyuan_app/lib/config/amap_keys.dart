/// ============================================================================
/// 高德开放平台密钥
/// ----------------------------------------------------------------------------
/// 高德的 Key 按「服务平台」隔离，三种 Key 互不通用：
///   · Web 服务 Key —— 只能调 restapi.amap.com（逆地理、周边 POI 搜索）
///   · iOS Key      —— 只能给 iOS SDK 用，必须绑定 Bundle ID
///   · Android Key  —— 只能给 Android SDK 用，必须绑定包名 + 签名 SHA1
///
/// 安全约定：本文件只做「注入值的读取」，绝不在此硬编码真实 Key。
/// 本地值放在 .amap.env（已被 .gitignore 排除），构建脚本读取后通过
/// --dart-define 注入；iOS 原生侧由 ios/Flutter/Local.xcconfig 提供同名变量。
/// ============================================================================
class AmapKeys {
  AmapKeys._();

  static const String web = String.fromEnvironment('AMAP_WEB_KEY');
  static const String ios = String.fromEnvironment('AMAP_IOS_KEY');
  static const String android = String.fromEnvironment('AMAP_ANDROID_KEY');

  static bool isConfigured(String key) =>
      key.isNotEmpty && !key.startsWith('YOUR_');
}
