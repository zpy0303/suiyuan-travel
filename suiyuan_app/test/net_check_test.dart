import 'package:flutter_test/flutter_test.dart';
import 'package:suiyuan_travel/utils/net_check.dart';

void main() {
  group('地址解析', () {
    test('从 baseUrl 取 host 与 port', () {
      expect(NetCheck.hostOf('http://192.168.60.111:8080'), '192.168.60.111');
      expect(NetCheck.portOf('http://192.168.60.111:8080'), '8080');
      expect(NetCheck.hostOf('https://api.example.com'), 'api.example.com');
      expect(NetCheck.hostOf('不是地址'), isNull);
    });

    test('IPv4 识别', () {
      expect(NetCheck.isIpv4('192.168.60.111'), isTrue);
      expect(NetCheck.isIpv4('192.168.60'), isFalse);
      expect(NetCheck.isIpv4('api.example.com'), isFalse);
    });
  });

  group('网段判断', () {
    test('前三段相同才算同一 /24', () {
      expect(NetCheck.sameSubnet24('192.168.60.111', '192.168.60.5'), isTrue);
      expect(NetCheck.sameSubnet24('192.168.60.111', '192.168.61.5'), isFalse);
      expect(NetCheck.sameSubnet24('10.0.0.2', '192.168.60.111'), isFalse);
      expect(NetCheck.sameSubnet24('不是IP', '192.168.60.111'), isFalse);
    });

    test('本机地址里只要有一个同网段即可', () {
      expect(
        NetCheck.anyInServerSubnet(<String>['192.168.60.120', '10.0.0.2'],
            '192.168.60.111'),
        isTrue,
      );
      expect(
        NetCheck.anyInServerSubnet(<String>['192.168.1.20'], '192.168.60.111'),
        isFalse,
      );
      expect(NetCheck.anyInServerSubnet(<String>[], '192.168.60.111'), isFalse);
    });
  });

  group('诊断结论', () {
    test('可达时不提示', () {
      expect(
        NetCheck.diagnose(
          serverUrl: 'http://192.168.60.111:8080',
          localIps: <String>['192.168.60.120'],
          reachable: true,
        ),
        isNull,
      );
    });

    test('地址写成 127.0.0.1 直接点出来', () {
      final String? msg = NetCheck.diagnose(
        serverUrl: 'http://127.0.0.1:8080',
        localIps: <String>['192.168.60.120'],
        reachable: false,
      );
      expect(msg, contains('手机自己'));
    });

    test('不同网段 → 提示连错 Wi-Fi', () {
      final String? msg = NetCheck.diagnose(
        serverUrl: 'http://192.168.60.111:8080',
        localIps: <String>['192.168.1.20'],
        reachable: false,
      );
      expect(msg, contains('不在同一网段'));
    });

    test('同网段仍不通 → 提示客户端隔离或防火墙', () {
      final String? msg = NetCheck.diagnose(
        serverUrl: 'http://192.168.60.111:8080',
        localIps: <String>['192.168.60.120'],
        reachable: false,
      );
      expect(msg, contains('客户端隔离'));
    });
  });
}
