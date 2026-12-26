import 'dart:io';

/// 服务器地址 / 出站 URL 校验失败异常（面向用户的可读中文说明）。
class ServerUrlException implements Exception {
  const ServerUrlException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 方案 A（代码级护栏版）服务器地址规范化与安全校验器。
///
/// 职责边界：
/// - [validateOrigin]：校验并规范化服务器根地址（`scheme://host[:port]`），
///   用于保存配置、切服比对与健康探活；严格拒绝 userInfo、query、fragment、非根 path。
/// - [validateOutboundUrl]：校验任意完整出站 URL（允许 path/query，如 API 请求或预签名下载），
///   但强制执行完全一致的协议/主机/方案 A 明文护栏，杜绝任何出站绕过。
///
/// ## 方案 A 明文护栏（不可绕过）
/// - `https://`：允许任意合法 host（域名 / IDN / IPv4 / IPv6）。
/// - `http://`：仅允许 `localhost` 与下列私网/本机 IP 字面量：
///   - `127.0.0.1`、`::1`
///   - RFC1918 私网：`10.0.0.0/8`、`172.16.0.0/12`、`192.168.0.0/16`
///   - Tailscale / CGNAT：`100.64.0.0/10`
///   - IPv6 ULA：`fc00::/7`
/// - 所有公网 IP、公网域名、非 IP 主机名（如 `*.local`、`nas.lan`）、
///   `0.0.0.0`、组播、链路本地与保留段走 `http://` 一律拒绝。
abstract final class ServerUrlValidator {
  static final RegExp _schemePrefix = RegExp(r'^([a-zA-Z][a-zA-Z0-9+.-]*)://');
  static final RegExp _portDigits = RegExp(r'^[1-9]\d{0,4}$');
  static final RegExp _whitespace = RegExp(r'\s');
  static final RegExp _ipv4Candidate = RegExp(r'^\d+(\.\d+){3}$');
  static final RegExp _asciiLabel = RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$');
  static final RegExp _numericOrHex = RegExp(r'^(?:\d+|0x[0-9a-f]+)$');

  /// 校验并规范化服务器根地址，返回标准 origin（`scheme://host[:port]`）。
  ///
  /// 失败抛出 [ServerUrlException]。
  static String validateOrigin(String raw) {
    final parsed = _parseAndCheck(raw, allowPathAndQuery: false);
    return parsed.origin;
  }

  /// 校验完整出站 URL（允许含路径与查询串），返回规范化后的 origin。
  ///
  /// 用于 `NmClient` 出站拦截与 `DownloadService.download()`，确保预签名链接等
  /// 出站路径同样受方案 A 明文护栏约束，不留绕过口。
  static String validateOutboundUrl(String raw) {
    final parsed = _parseAndCheck(raw, allowPathAndQuery: true);
    return parsed.origin;
  }

  /// 判断两个地址规范化后是否指向同一服务器 origin；任一非法返回 false。
  static bool isSameOrigin(String a, String b) {
    try {
      return validateOrigin(a) == validateOrigin(b);
    } on ServerUrlException {
      return false;
    }
  }

  /// 是否属于明文 `http://` 地址。
  static bool isCleartextOrigin(String origin) =>
      origin.trim().toLowerCase().startsWith('http://');

  static ({String origin}) _parseAndCheck(
    String raw, {
    required bool allowPathAndQuery,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const ServerUrlException('服务器地址不能为空');
    }
    if (_whitespace.hasMatch(trimmed)) {
      throw const ServerUrlException('服务器地址不能包含空白字符');
    }
    if (trimmed.contains(r'\')) {
      throw const ServerUrlException('服务器地址格式不正确');
    }

    final schemeMatch = _schemePrefix.firstMatch(trimmed);
    if (schemeMatch == null) {
      throw const ServerUrlException('请以 http:// 或 https:// 开头填写服务器地址');
    }
    final scheme = schemeMatch.group(1)!.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      throw const ServerUrlException('仅支持 http:// 或 https:// 协议');
    }

    final afterScheme = trimmed.substring(schemeMatch.end);
    if (afterScheme.isEmpty) {
      throw const ServerUrlException('服务器地址缺少主机名');
    }

    // 拆分 authority 与后续 path/query/fragment（必须在 Uri 解析前完成以防静默容错）。
    final sepIndex = afterScheme.indexOf(RegExp(r'[/?#]'));
    final authority =
        sepIndex == -1 ? afterScheme : afterScheme.substring(0, sepIndex);
    final remainder = sepIndex == -1 ? '' : afterScheme.substring(sepIndex);

    if (!allowPathAndQuery && remainder.isNotEmpty) {
      if (remainder.contains('?')) {
        throw const ServerUrlException('服务器地址不能包含查询参数（?）');
      }
      if (remainder.contains('#')) {
        throw const ServerUrlException('服务器地址不能包含锚点（#）');
      }
      if (remainder != '/') {
        throw const ServerUrlException('暂不支持子路径部署，请填写服务器根地址');
      }
    }

    if (authority.isEmpty) {
      throw const ServerUrlException('服务器地址缺少主机名');
    }
    if (authority.contains('@')) {
      throw const ServerUrlException('服务器地址不允许包含账号凭据（@）');
    }

    final (:rawHost, :port) = _splitAuthority(authority);
    final (:canonicalHost, :cleartextAllowed) = _validateAndNormalizeHost(
      rawHost,
      scheme: scheme,
    );

    if (scheme == 'http' && !cleartextAllowed) {
      throw const ServerUrlException(
        '公网地址或非本机域名禁止使用明文 http://，请改用 https:// 或填写局域网 / Tailscale IP',
      );
    }

    final isDefaultPort =
        (scheme == 'http' && port == 80) || (scheme == 'https' && port == 443);
    final portSuffix = (port == null || isDefaultPort) ? '' : ':$port';
    return (origin: '$scheme://$canonicalHost$portSuffix');
  }

  static ({String rawHost, int? port}) _splitAuthority(String authority) {
    if (authority.startsWith('[')) {
      final closeIdx = authority.indexOf(']');
      if (closeIdx <= 1) {
        throw const ServerUrlException('IPv6 地址括号格式不正确');
      }
      final ipv6Inner = authority.substring(0, closeIdx + 1);
      final rest = authority.substring(closeIdx + 1);
      if (rest.isEmpty) {
        return (rawHost: ipv6Inner, port: null);
      }
      if (!rest.startsWith(':')) {
        throw const ServerUrlException('IPv6 地址端口格式不正确');
      }
      return (rawHost: ipv6Inner, port: _parsePort(rest.substring(1)));
    }

    if (authority.contains('[') || authority.contains(']')) {
      throw const ServerUrlException('主机名格式不正确');
    }

    final firstColon = authority.indexOf(':');
    if (firstColon == -1) {
      return (rawHost: authority, port: null);
    }
    if (authority.indexOf(':', firstColon + 1) != -1) {
      throw const ServerUrlException('IPv6 地址必须使用方括号包裹，例如 http://[::1]:8080');
    }
    final hostPart = authority.substring(0, firstColon);
    final portPart = authority.substring(firstColon + 1);
    return (rawHost: hostPart, port: _parsePort(portPart));
  }

  static int _parsePort(String rawPort) {
    if (!_portDigits.hasMatch(rawPort)) {
      throw const ServerUrlException('端口号必须为 1–65535 之间的整数');
    }
    final value = int.tryParse(rawPort);
    if (value == null || value < 1 || value > 65535) {
      throw const ServerUrlException('端口号必须为 1–65535 之间的整数');
    }
    return value;
  }

  static ({String canonicalHost, bool cleartextAllowed})
      _validateAndNormalizeHost(
    String rawHost, {
    required String scheme,
  }) {
    if (rawHost.isEmpty) {
      throw const ServerUrlException('服务器地址缺少主机名');
    }

    // 1) IPv6 字面量（带方括号）
    if (rawHost.startsWith('[')) {
      final inner = rawHost.substring(1, rawHost.length - 1);
      if (inner.contains('%')) {
        throw const ServerUrlException('不支持带网卡作用域（%）的 IPv6 地址');
      }
      final parsed = InternetAddress.tryParse(inner);
      if (parsed == null ||
          parsed.type != InternetAddressType.IPv6 ||
          parsed.rawAddress.length != 16) {
        throw const ServerUrlException('IPv6 地址格式不正确');
      }
      final canonical = _canonicalizeIpv6(parsed.rawAddress);
      final cleartextOk = _isAllowedCleartextIpv6(parsed.rawAddress);
      return (canonicalHost: '[$canonical]', cleartextAllowed: cleartextOk);
    }

    // 2) 严格点分十进制 IPv4 字面量（拒绝尾点与前导零八进制绕过）
    if (_ipv4Candidate.hasMatch(rawHost)) {
      final parts = rawHost.split('.');
      final octets = <int>[];
      for (final p in parts) {
        if (p.length > 1 && p.startsWith('0')) {
          throw const ServerUrlException('IPv4 地址不允许包含前导零');
        }
        final v = int.tryParse(p);
        if (v == null || v < 0 || v > 255) {
          throw const ServerUrlException('IPv4 地址超出合法范围（0–255）');
        }
        octets.add(v);
      }
      final canonical = octets.join('.');
      final cleartextOk = _isAllowedCleartextIpv4(octets);
      return (canonicalHost: canonical, cleartextAllowed: cleartextOk);
    }

    // 去除合法 FQDN 单个尾点（拒绝连续双点、前导点以及给 IPv4 加尾点）。
    if (rawHost.startsWith('.') || rawHost.contains('..')) {
      throw const ServerUrlException('主机名格式不正确');
    }
    final stripped =
        rawHost.endsWith('.') ? rawHost.substring(0, rawHost.length - 1) : rawHost;
    if (stripped.isEmpty || _ipv4Candidate.hasMatch(stripped)) {
      throw const ServerUrlException('主机名格式不正确');
    }

    // 3) 域名 / localhost / IDN（转 Punycode）
    final lower = stripped.toLowerCase();
    final rawLabels = lower.split('.');
    // 拦截短格式/整数/十六进制 IP 绕过（如 127.1、2130706433、0x7f000001）。
    if (_numericOrHex.hasMatch(rawLabels.last)) {
      throw const ServerUrlException('主机名格式不正确，IP 地址请使用标准点分十进制');
    }

    final asciiLabels = <String>[];
    for (final label in rawLabels) {
      if (label.isEmpty) {
        throw const ServerUrlException('主机名格式不正确');
      }
      final encoded = _encodeIdnLabel(label);
      if (!_asciiLabel.hasMatch(encoded)) {
        throw const ServerUrlException('主机名包含非法字符');
      }
      asciiLabels.add(encoded);
    }

    final canonical = asciiLabels.join('.');
    if (canonical.length > 253) {
      throw const ServerUrlException('主机名长度超过限制');
    }

    // 方案 A：非 IP 主机名仅 exact `localhost` 允许明文 http://，其余一律要求 https://。
    final cleartextOk = canonical == 'localhost';
    return (canonicalHost: canonical, cleartextAllowed: cleartextOk);
  }

  /// 允许明文 `http://` 的 IPv4 白名单：
  /// `127.0.0.1`、RFC1918（`10/8`、`172.16/12`、`192.168/16`）、Tailscale/CGNAT（`100.64/10`）。
  static bool _isAllowedCleartextIpv4(List<int> b) {
    final b0 = b[0];
    final b1 = b[1];
    final b2 = b[2];
    final b3 = b[3];
    if (b0 == 127 && b1 == 0 && b2 == 0 && b3 == 1) return true;
    if (b0 == 10) return true;
    if (b0 == 172 && b1 >= 16 && b1 <= 31) return true;
    if (b0 == 192 && b1 == 168) return true;
    if (b0 == 100 && b1 >= 64 && b1 <= 127) return true;
    return false;
  }

  /// 允许明文 `http://` 的 IPv6 白名单：`::1` 与 ULA `fc00::/7`。
  static bool _isAllowedCleartextIpv6(List<int> b) {
    // ::1
    var isLoopback = b[15] == 1;
    for (var i = 0; i < 15 && isLoopback; i++) {
      if (b[i] != 0) isLoopback = false;
    }
    if (isLoopback) return true;
    // fc00::/7 (fc00:: .. fdff:...)
    if ((b[0] & 0xfe) == 0xfc) return true;
    return false;
  }

  /// RFC 5952 规范压缩小写 IPv6 文本表示（不依赖宿主机 libc 差异）。
  static String _canonicalizeIpv6(List<int> bytes) {
    final groups = List<int>.generate(
      8,
      (i) => (bytes[i * 2] << 8) | bytes[i * 2 + 1],
    );
    var bestStart = -1;
    var bestLen = 0;
    var curStart = -1;
    var curLen = 0;
    for (var i = 0; i < 8; i++) {
      if (groups[i] == 0) {
        if (curStart == -1) curStart = i;
        curLen++;
        if (curLen > bestLen) {
          bestStart = curStart;
          bestLen = curLen;
        }
      } else {
        curStart = -1;
        curLen = 0;
      }
    }
    if (bestLen < 2) {
      return groups.map((g) => g.toRadixString(16)).join(':');
    }
    final head =
        groups.sublist(0, bestStart).map((g) => g.toRadixString(16)).join(':');
    final tail = groups
        .sublist(bestStart + bestLen)
        .map((g) => g.toRadixString(16))
        .join(':');
    return '$head::$tail';
  }

  /// RFC 3492 Punycode 标签编码（仅对含非 ASCII 字符的 IDN 标签转 `xn--...`）。
  static String _encodeIdnLabel(String label) {
    final runes = label.runes.toList();
    final hasNonAscii = runes.any((r) => r >= 0x80);
    if (!hasNonAscii) return label;
    if (label.startsWith('xn--')) {
      throw const ServerUrlException('主机名包含非法 Punycode 前缀');
    }

    const base = 36;
    const tMin = 1;
    const tMax = 26;
    const skew = 38;
    const damp = 700;
    const initialBias = 72;
    const initialN = 128;

    int adapt(int delta, int numPoints, bool firstTime) {
      var d = firstTime ? delta ~/ damp : delta >> 1;
      d += d ~/ numPoints;
      var k = 0;
      while (d > ((base - tMin) * tMax) ~/ 2) {
        d ~/= (base - tMin);
        k += base;
      }
      return k + (((base - tMin + 1) * d) ~/ (d + skew));
    }

    int encodeDigit(int d) => d + 22 + 75 * (d < 26 ? 1 : 0);

    final output = StringBuffer('xn--');
    var basicCount = 0;
    for (final r in runes) {
      if (r < 0x80) {
        output.writeCharCode(r);
        basicCount++;
      }
    }
    var h = basicCount;
    if (basicCount > 0) output.write('-');

    var n = initialN;
    var delta = 0;
    var bias = initialBias;

    while (h < runes.length) {
      var m = 0x10FFFF;
      for (final r in runes) {
        if (r >= n && r < m) m = r;
      }
      delta += (m - n) * (h + 1);
      n = m;

      for (final r in runes) {
        if (r < n) {
          delta++;
        } else if (r == n) {
          var q = delta;
          for (var k = base;; k += base) {
            final t = k <= bias ? tMin : (k >= bias + tMax ? tMax : k - bias);
            if (q < t) break;
            output.writeCharCode(encodeDigit(t + ((q - t) % (base - t))));
            q = (q - t) ~/ (base - t);
          }
          output.writeCharCode(encodeDigit(q));
          bias = adapt(delta, h + 1, h == basicCount);
          delta = 0;
          h++;
        }
      }
      delta++;
      n++;
    }
    return output.toString();
  }
}
