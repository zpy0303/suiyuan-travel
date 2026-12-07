import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../state/app_state.dart';
import '../utils/account_rules.dart';
import 'network_check_screen.dart';

/// 登录 / 注册。
///
/// 两条路：手机号，或自定义账号名。两者共用密码登录，服务端按格式自动识别，
/// 所以用户不用记住「我当时是用手机号还是账号名注册的」。
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _registering = false; // false = 登录，true = 注册
  String _accountType = 'phone'; // phone | username

  final TextEditingController _account = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _nickname = TextEditingController();

  /// 切换手机号/账号名时要用它主动重开键盘：iOS 上已弹出的键盘不会因为
  /// keyboardType 变化而自动换成另一种，必须重新聚焦才会生效。
  final FocusNode _accountFocus = FocusNode();

  bool _obscure = true;
  bool _agree = false;
  bool _checkingAccount = false;
  bool? _accountAvailable; // 账号名可用性（仅注册 + 账号名时展示）

  @override
  void dispose() {
    _account.dispose();
    _password.dispose();
    _nickname.dispose();
    _accountFocus.dispose();
    super.dispose();
  }

  /// 只有「注册 + 手机号」才限制成数字键盘。
  /// 登录时一个框要同时收手机号和账号名，锁成数字键盘会让用账号名注册的人
  /// 永远登录不进来——这是之前真实踩过的坑。
  bool get _phoneMode => _registering && _accountType == 'phone';

  String? _validateLocal(AppState state) {
    final String? accountError = _registering
        ? AccountRules.validateAccount(_account.text, phoneMode: _phoneMode)
        : AccountRules.validateLoginAccount(_account.text);
    if (accountError != null) return accountError;
    if (_registering) {
      final pwError = AccountRules.validatePassword(_password.text);
      if (pwError != null) return pwError;
      if (!_agree) return '请先阅读并同意用户协议与隐私政策';
      if (!_phoneMode && _accountAvailable == false) {
        return '该账号名已被占用，换一个试试';
      }
    } else if (_password.text.isEmpty) {
      return '请输入密码';
    }
    return null;
  }

  Future<void> _submit() async {
    final state = context.read<AppState>();
    state.authError = null;
    final err = _validateLocal(state);
    if (err != null) {
      state.authError = err;
      state.notify();
      return;
    }
    FocusScope.of(context).unfocus();

    final ok = _registering
        ? await state.register(
            account: _account.text.trim(),
            accountType: _accountType,
            password: _password.text,
            nickname: _nickname.text.trim(),
          )
        : await state.login(
            account: _account.text.trim(),
            password: _password.text,
          );
    if (!mounted) return;

    // 账号不存在时直接切到注册，省得用户自己再点一次
    if (!ok && !_registering && (state.authError?.contains('不存在') ?? false)) {
      setState(() {
        _registering = true;
        _accountAvailable = null;
      });
      _toast('该账号还没注册，已切到注册模式');
    }
  }

  Future<void> _checkAvailability() async {
    if (_phoneMode || !_registering) return;
    final account = _account.text.trim();
    if (account.length < 3) return;
    setState(() => _checkingAccount = true);
    final available = await context.read<AppState>().isAccountAvailable(
          account,
          type: _accountType,
        );
    if (!mounted) return;
    setState(() {
      _checkingAccount = false;
      _accountAvailable = available;
    });
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      duration: const Duration(seconds: 3),
      behavior: SnackBarBehavior.floating,
    ));
  }

  void _showAgreement() {
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('用户协议与隐私政策', style: TextStyle(fontSize: 16)),
        content: const SingleChildScrollView(
          child: Text(
            '随缘旅行需要用到以下信息才能提供随机推荐服务：\n\n'
            '· 位置信息：用于就近推荐与到达打卡，仅在室内使用期间获取；\n'
            '· 账号信息：手机号或账号名仅用于登录与找回账号，展示时已脱敏；\n'
            '· 评价与打卡记录：用于计算景点评分与展示真实评价。\n\n'
            '我们不会向第三方出售你的个人信息。你可以随时在「我的 → 账号」中退出登录，'
            '退出后本地缓存的账号信息会被清除。',
            style: TextStyle(fontSize: 12, height: 1.7),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('知道了')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _brand(),
                const SizedBox(height: 26),
                _modeTabs(),
                const SizedBox(height: 18),
                if (_registering) _accountTypeTabs(),
                if (_registering) const SizedBox(height: 12),
                _accountField(),
                const SizedBox(height: 12),
                _passwordField(),
                if (_registering) ...<Widget>[
                  const SizedBox(height: 12),
                  _nicknameField(),
                  const SizedBox(height: 14),
                  _agreementRow(),
                ],
                if (state.authError != null) ...<Widget>[
                  const SizedBox(height: 12),
                  _errorBox(state.authError!),
                ],
                const SizedBox(height: 20),
                _submitButton(state),
                const SizedBox(height: 6),
                if (!_registering)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => _toast('账号由手机号或账号名创建。'
                          '若忘记密码，可先用原手机号重新注册一个账号，'
                          '或联系客服协助重置。'),
                      child: const Text('忘记密码？',
                          style: TextStyle(
                              fontSize: 12, color: AppColors.sub)),
                    ),
                  ),
                const SizedBox(height: 10),
                _guestEntry(state),
                const SizedBox(height: 22),
                _hint(),
                const SizedBox(height: 8),
                Center(
                  child: TextButton.icon(
                    onPressed: _openNetworkCheck,
                    icon: const Icon(Icons.wifi_tethering,
                        size: 14, color: AppColors.sub),
                    label: const Text('连不上服务器？点此自检',
                        style: TextStyle(fontSize: 11.5, color: AppColors.sub)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _brand() {
    return Row(
      children: <Widget>[
        Container(
          width: 54,
          height: 54,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[Color(0xFF5AA981), Color(0xFF1C5540)],
            ),
          ),
          child: const Icon(Icons.explore_outlined, color: Colors.white, size: 28),
        ),
        const SizedBox(width: 14),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text.rich(
              TextSpan(
                text: '随缘',
                style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink),
                children: <TextSpan>[
                  TextSpan(
                      text: '旅行',
                      style: TextStyle(color: AppColors.orange)),
                ],
              ),
            ),
            SizedBox(height: 2),
            Text('不设目的地，走到哪算哪',
                style: TextStyle(fontSize: 11.5, color: AppColors.sub)),
          ],
        ),
      ],
    );
  }

  Widget _modeTabs() {
    return Row(
      children: <Widget>[
        _TabButton(
          label: '登录',
          active: !_registering,
          onTap: () => _switchMode(false),
        ),
        const SizedBox(width: 8),
        _TabButton(
          label: '注册',
          active: _registering,
          onTap: () => _switchMode(true),
        ),
      ],
    );
  }

  /// 登录页与注册页的输入规则不同（登录不锁数字键盘），切换时先收键盘，
  /// 避免已弹出的键盘类型不跟着变。
  void _switchMode(bool registering) {
    if (_registering == registering) return;
    _accountFocus.unfocus();
    setState(() {
      _registering = registering;
      _accountAvailable = null;
    });
  }

  Widget _accountTypeTabs() {
    return Row(
      children: <Widget>[
        _SmallChip(
          label: '手机号注册',
          active: _phoneMode,
          onTap: () => _switchAccountType('phone'),
        ),
        const SizedBox(width: 8),
        _SmallChip(
          label: '自定义账号名',
          active: !_phoneMode,
          onTap: () => _switchAccountType('username'),
        ),
      ],
    );
  }

  /// 切换注册方式：清空已输入内容，并重新聚焦以弹出对应类型的键盘。
  /// 不做这一步的话，在手机号模式点开数字键盘后切到账号名，键盘会一直是
  /// 数字键盘——因为 iOS 不会就地替换已经呈现的键盘。
  void _switchAccountType(String type) {
    if (_accountType == type) return;
    _accountFocus.unfocus();
    setState(() {
      _accountType = type;
      _account.clear();
      _accountAvailable = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _accountFocus.requestFocus();
    });
  }

  Widget _accountField() {
    final bool loginMode = !_registering;
    return _Field(
      label: _phoneMode
          ? '手机号'
          : (loginMode ? '手机号 / 账号名' : '账号名'),
      child: TextField(
        // key 必须随模式变化：否则 Flutter 复用同一个 TextField，
        // inputFormatters 与已弹出的键盘都可能沿用上一种模式的配置。
        key: ValueKey<String>('account-$_registering-$_accountType'),
        controller: _account,
        focusNode: _accountFocus,
        keyboardType: _phoneMode ? TextInputType.phone : TextInputType.text,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: TextInputAction.next,
        onChanged: (_) => setState(() {
          _accountAvailable = null;
        }),
        onEditingComplete: _checkAvailability,
        inputFormatters: _phoneMode
            ? <TextInputFormatter>[
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(11),
              ]
            : <TextInputFormatter>[LengthLimitingTextInputFormatter(20)],
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: _phoneMode
              ? '11 位手机号'
              : (loginMode ? '手机号，或注册时的账号名' : '3~20 位，字母/数字/下划线/汉字'),
          hintStyle: const TextStyle(fontSize: 12.5, color: AppColors.faint),
          prefixIcon: Icon(
              _phoneMode ? Icons.smartphone : Icons.alternate_email,
              size: 17,
              color: AppColors.sub),
          suffixIcon: _registering && !_phoneMode
              ? _availabilityIcon()
              : null,
          filled: true,
          fillColor: Colors.white,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          border: _border(AppColors.line),
          enabledBorder: _border(AppColors.line),
          focusedBorder: _border(AppColors.green2),
        ),
      ),
    );
  }

  Widget? _availabilityIcon() {
    if (_checkingAccount) {
      return const Padding(
        padding: EdgeInsets.all(14),
        child: SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_accountAvailable == null) return null;
    return Icon(
      _accountAvailable! ? Icons.check_circle : Icons.cancel,
      size: 18,
      color: _accountAvailable! ? AppColors.green2 : AppColors.red,
    );
  }

  Widget _passwordField() {
    return _Field(
      label: '密码',
      child: TextField(
        controller: _password,
        obscureText: _obscure,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: _registering ? '至少 8 位，含字母和数字' : '请输入密码',
          hintStyle: const TextStyle(fontSize: 12.5, color: AppColors.faint),
          prefixIcon: const Icon(Icons.lock_outline,
              size: 17, color: AppColors.sub),
          suffixIcon: IconButton(
            onPressed: () => setState(() => _obscure = !_obscure),
            icon: Icon(
              _obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
              size: 18,
              color: AppColors.sub,
            ),
          ),
          filled: true,
          fillColor: Colors.white,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          border: _border(AppColors.line),
          enabledBorder: _border(AppColors.line),
          focusedBorder: _border(AppColors.green2),
        ),
      ),
    );
  }

  Widget _nicknameField() {
    return _Field(
      label: '昵称（可选）',
      child: TextField(
        controller: _nickname,
        textInputAction: TextInputAction.done,
        maxLength: 16,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: _phoneMode ? '不填则显示「旅人+手机尾号」' : '不填则用账号名',
          hintStyle: const TextStyle(fontSize: 12.5, color: AppColors.faint),
          counterText: '',
          prefixIcon: const Icon(Icons.badge_outlined,
              size: 17, color: AppColors.sub),
          filled: true,
          fillColor: Colors.white,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          border: _border(AppColors.line),
          enabledBorder: _border(AppColors.line),
          focusedBorder: _border(AppColors.green2),
        ),
      ),
    );
  }

  Widget _agreementRow() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 24,
          height: 24,
          child: Checkbox(
            value: _agree,
            activeColor: AppColors.green,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: (bool? v) => setState(() => _agree = v ?? false),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: GestureDetector(
            onTap: _showAgreement,
            child: const Text.rich(
              TextSpan(
                text: '我已阅读并同意',
                style: TextStyle(fontSize: 11.5, color: AppColors.sub),
                children: <TextSpan>[
                  TextSpan(
                      text: '《用户协议》',
                      style: TextStyle(
                          color: AppColors.green, fontWeight: FontWeight.w600)),
                  TextSpan(text: '与'),
                  TextSpan(
                      text: '《隐私政策》',
                      style: TextStyle(
                          color: AppColors.green, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _errorBox(String message) {
    // 网络类错误给一个直达自检的入口，别让用户对着「连不上」干瞪眼
    final bool looksNetwork = message.contains('连不上') ||
        message.contains('超时') ||
        message.contains('本地网络') ||
        message.contains('不在同一个网络') ||
        message.contains('拒绝连接');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.orangeLight,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: const Icon(Icons.error_outline,
                    size: 15, color: AppColors.orange),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(message,
                    style: const TextStyle(
                        fontSize: 12, height: 1.45, color: Color(0xFF9A5A22))),
              ),
            ],
          ),
          if (looksNetwork)
            Padding(
              padding: const EdgeInsets.only(left: 22, top: 4),
              child: GestureDetector(
                onTap: _openNetworkCheck,
                child: const Text('点这里做一次网络自检 →',
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.green)),
              ),
            ),
        ],
      ),
    );
  }

  void _openNetworkCheck() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext ctx) => const NetworkCheckScreen(),
      ),
    );
  }

  Widget _submitButton(AppState state) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: state.authBusy ? null : _submit,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.green,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.green.withValues(alpha: 0.5),
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 15),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14)),
        ),
        child: state.authBusy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : Text(
                _registering ? '注册并进入' : '登录',
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w700),
              ),
      ),
    );
  }

  Widget _guestEntry(AppState state) {
    return Center(
      child: TextButton.icon(
        onPressed: state.authBusy ? null : () => state.continueAsGuest(),
        icon: const Icon(Icons.hiking, size: 16, color: AppColors.sub),
        label: const Text('先随便逛逛（游客模式）',
            style: TextStyle(
                fontSize: 12.5,
                color: AppColors.sub,
                fontWeight: FontWeight.w600)),
      ),
    );
  }

  Widget _hint() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.greenLight,
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.info_outline, size: 14, color: AppColors.green),
              SizedBox(width: 6),
              Text('关于账号',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.green)),
            ],
          ),
          SizedBox(height: 6),
          Text(
            '手机号和自定义账号名都能登录，登录框只填一个就行。'
            '游客模式下打卡、评价照常可用，注册后会把当前设备上的记录接到新账号上。',
            style: TextStyle(fontSize: 11, height: 1.6, color: Color(0xFF4F6B5C)),
          ),
        ],
      ),
    );
  }

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: color),
      );
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 6),
          child: Text(label,
              style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.sub)),
        ),
        child,
      ],
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.active,
    required this.onTap,
  });
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
        decoration: BoxDecoration(
          color: active ? AppColors.green : Colors.white,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
              color: active ? AppColors.green : AppColors.line),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 13.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? Colors.white : AppColors.sub)),
      ),
    );
  }
}

class _SmallChip extends StatelessWidget {
  const _SmallChip({
    required this.label,
    required this.active,
    required this.onTap,
  });
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppColors.greenLight : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: active ? AppColors.green2 : AppColors.line),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 12,
                fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                color: active ? AppColors.green : const Color(0xFF5C6C61))),
      ),
    );
  }
}
