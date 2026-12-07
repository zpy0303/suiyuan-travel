/// 账号规则：与后端 src/accounts.js 保持一致（同一套规则写两遍容易走偏，
/// 所以客户端这里集中一处，并由单元测试锁住）。
class AccountRules {
  AccountRules._();

  /// 中国大陆手机号
  static final RegExp phone = RegExp(r'^1[3-9]\d{9}$');

  /// 自定义账号名：3~20 位，字母 / 数字 / 下划线 / 汉字
  static final RegExp username =
      RegExp(r'^[A-Za-z0-9_\u4e00-\u9fa5]{3,20}$');

  static bool isPhone(String value) => phone.hasMatch(value.trim());

  /// 服务端按格式自动识别，登录框只填一个即可
  static String detectType(String value) =>
      isPhone(value) ? 'phone' : 'username';

  /// 返回 null 表示通过，否则是可直接展示的错误原因
  static String? validateAccount(String value, {required bool phoneMode}) {
    final v = value.trim();
    if (v.isEmpty) return phoneMode ? '请输入手机号' : '请输入账号名';
    if (phoneMode) {
      if (!isPhone(v)) return '手机号格式不正确（11 位，1 开头）';
      return null;
    }
    if (!username.hasMatch(v)) {
      return '账号名需 3~20 位，仅支持字母、数字、下划线、汉字';
    }
    if (RegExp(r'^\d+$').hasMatch(v)) {
      return '账号名不能全是数字，否则无法与手机号区分';
    }
    return null;
  }

  /// 登录框：一个输入框同时接受手机号和账号名，服务端按格式自动识别。
  /// 不能复用 [validateAccount]——那边必须二选一，登录时无从判断。
  static String? validateLoginAccount(String value) {
    final String v = value.trim();
    if (v.isEmpty) return '请输入手机号或账号名';
    if (isPhone(v)) return null;
    if (!username.hasMatch(v)) {
      return '账号名需 3~20 位，仅支持字母、数字、下划线、汉字';
    }
    return null;
  }

  /// 密码：8~64 位，且同时包含字母和数字
  static String? validatePassword(String value) {
    if (value.isEmpty) return '请输入密码';
    if (value.length < 8) return '密码至少 8 位';
    if (value.length > 64) return '密码最多 64 位';
    if (!RegExp(r'[A-Za-z]').hasMatch(value) || !RegExp(r'\d').hasMatch(value)) {
      return '密码需同时包含字母和数字';
    }
    return null;
  }
}
