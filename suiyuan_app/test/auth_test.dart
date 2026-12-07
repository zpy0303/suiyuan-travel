import 'package:flutter_test/flutter_test.dart';
import 'package:suiyuan_travel/models/models.dart';
import 'package:suiyuan_travel/utils/account_rules.dart';

void main() {
  group('手机号 / 账号名识别', () {
    test('11 位 1 开头识别为手机号', () {
      expect(AccountRules.isPhone('13800001111'), isTrue);
      expect(AccountRules.isPhone('19912345678'), isTrue);
      expect(AccountRules.detectType('13800001111'), 'phone');
    });

    test('非手机号一律按账号名处理', () {
      expect(AccountRules.isPhone('12800001111'), isFalse); // 第二位不能是 2
      expect(AccountRules.isPhone('1380000111'), isFalse); // 10 位
      expect(AccountRules.detectType('luren_jia'), 'username');
      expect(AccountRules.detectType('旅人甲'), 'username');
    });
  });

  group('账号名校验', () {
    test('长度与字符集', () {
      expect(AccountRules.validateAccount('ab', phoneMode: false), isNotNull);
      expect(AccountRules.validateAccount('luren_jia', phoneMode: false), isNull);
      expect(AccountRules.validateAccount('旅人甲', phoneMode: false), isNull);
      expect(AccountRules.validateAccount('a' * 21, phoneMode: false), isNotNull);
      expect(AccountRules.validateAccount('luren jia', phoneMode: false), isNotNull);
      expect(AccountRules.validateAccount('luren!', phoneMode: false), isNotNull);
    });

    test('纯数字账号名会被拒（否则和手机号分不清）', () {
      expect(AccountRules.validateAccount('12345678', phoneMode: false),
          contains('不能全是数字'));
    });

    test('手机号模式下校验格式', () {
      expect(AccountRules.validateAccount('12345', phoneMode: true), isNotNull);
      expect(AccountRules.validateAccount('13800001111', phoneMode: true), isNull);
      expect(AccountRules.validateAccount('', phoneMode: true), contains('请输入'));
    });
  });

  group('登录账号校验（手机号与账号名共用一个输入框）', () {
    test('两种标识都放行', () {
      expect(AccountRules.validateLoginAccount('13800001111'), isNull);
      expect(AccountRules.validateLoginAccount('luren_jia'), isNull);
      expect(AccountRules.validateLoginAccount('旅人甲'), isNull);
      expect(AccountRules.validateLoginAccount('  luren_jia  '), isNull);
    });

    test('空值与非法字符给出提示', () {
      expect(AccountRules.validateLoginAccount(''), contains('请输入'));
      expect(AccountRules.validateLoginAccount('ab'), isNotNull);
      expect(AccountRules.validateLoginAccount('luren jia'), isNotNull);
    });

    test('注册用的 validateAccount 仍然强制二选一', () {
      // 登录放宽不能把注册也带松：注册时手机号框不接受字母
      expect(AccountRules.validateAccount('luren_jia', phoneMode: true), isNotNull);
    });
  });

  group('密码规则', () {
    test('至少 8 位且含字母和数字', () {
      expect(AccountRules.validatePassword(''), isNotNull);
      expect(AccountRules.validatePassword('12345678'), isNotNull);
      expect(AccountRules.validatePassword('abcdefgh'), isNotNull);
      expect(AccountRules.validatePassword('abc123'), isNotNull);
      expect(AccountRules.validatePassword('sy2026abc'), isNull);
    });

    test('超长密码被拒', () {
      expect(AccountRules.validatePassword('a1${'x' * 64}'), isNotNull);
    });
  });

  group('AuthUser 解析', () {
    test('手机号账号：脱敏展示 + 非游客', () {
      final u = AuthUser.fromJson(<String, dynamic>{
        'id': 7,
        'nickname': '阿远',
        'phone': '138****1111',
        'accountType': 'phone',
        'avatarColor': '#4E9B96',
        'reputation': 100,
        'isGuest': false,
      });
      expect(u.hasAccount, isTrue);
      expect(u.isGuest, isFalse);
      expect(u.accountLabel, '138****1111');
      expect(u.accountTypeLabel, '手机号账号');
      expect(u.avatarLetter, '阿');
    });

    test('账号名账号', () {
      final u = AuthUser.fromJson(<String, dynamic>{
        'id': 8,
        'nickname': 'luren_jia',
        'username': 'luren_jia',
        'accountType': 'username',
      });
      expect(u.accountLabel, 'luren_jia');
      expect(u.accountTypeLabel, '账号名账号');
    });

    test('游客：没有手机号也没有账号名', () {
      final u = AuthUser.fromJson(<String, dynamic>{
        'id': 9,
        'nickname': '随缘旅人',
        'avatarColor': '#5B8F72',
      });
      expect(u.isGuest, isTrue);
      expect(u.hasAccount, isFalse);
      expect(u.accountLabel, '游客账号');
      expect(u.accountTypeLabel, '游客模式');
    });

    test('字段缺失时不崩', () {
      final u = AuthUser.fromJson(<String, dynamic>{});
      expect(u.id, 0);
      expect(u.nickname, '随缘旅人');
      expect(u.avatarLetter, '随');
    });
  });
}
