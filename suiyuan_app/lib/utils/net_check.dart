/// 网络自检的纯逻辑部分，方便单元测试（真机排查时全靠它给结论）。
class NetCheck {
  NetCheck._();

  static final RegExp _ipv4 = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');

  static bool isIpv4(String value) => _ipv4.hasMatch(value.trim());

  /// 从 `http://192.168.60.111:8080` 里取 host
  static String? hostOf(String baseUrl) {
    final Uri? u = Uri.tryParse(baseUrl.trim());
    final String? h = u?.host;
    return (h == null || h.isEmpty) ? null : h;
  }

  static String? portOf(String baseUrl) {
    final Uri? u = Uri.tryParse(baseUrl.trim());
    if (u == null || !u.hasPort) return null;
    return '${u.port}';
  }

  /// 是否同一 /24 网段。手机和电脑不在同一网段时，连接一定是超时而不是拒绝，
  /// 因为 SYN 根本到不了对端。
  static bool sameSubnet24(String a, String b) {
    if (!isIpv4(a) || !isIpv4(b)) return false;
    final List<String> pa = a.trim().split('.');
    final List<String> pb = b.trim().split('.');
    return pa[0] == pb[0] && pa[1] == pb[1] && pa[2] == pb[2];
  }

  /// 本机地址里是否有和服务器同网段的（用于判断「手机确实在这张网上」）
  static bool anyInServerSubnet(Iterable<String> localIps, String serverHost) {
    for (final String ip in localIps) {
      if (sameSubnet24(ip, serverHost)) return true;
    }
    return false;
  }

  /// 给用户看的结论。null 表示没发现问题。
  static String? diagnose({
    required String serverUrl,
    required Iterable<String> localIps,
    required bool? reachable,
  }) {
    final String? host = hostOf(serverUrl);
    if (host == null) return '服务器地址格式不对，应形如 http://192.168.60.111:8080';

    if (host == '127.0.0.1' || host == 'localhost') {
      return '服务器地址指向了 127.0.0.1，在手机上这代表手机自己。请改成电脑的局域网 IP。';
    }

    if (reachable == true) return null;

    if (isIpv4(host) && localIps.isNotEmpty) {
      if (!anyInServerSubnet(localIps, host)) {
        return '手机当前 IP 与服务器不在同一网段（手机：${localIps.join('、')}，'
            '服务器：$host）。请确认手机连的是和电脑同一个 Wi-Fi。';
      }
      return '手机与服务器在同一网段却连不上，通常是路由器开启了「客户端隔离 / AP 隔离」，'
          '或电脑防火墙拦了这个端口。可换一个 Wi-Fi，或用手机热点给电脑连。';
    }

    return '连接失败，请确认后端已启动且手机能访问该地址。';
  }
}
