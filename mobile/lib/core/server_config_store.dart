import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import 'runtime_config.dart';
import 'server_url_validator.dart';

/// 本机自定义服务器地址持久化存储（设备级，不绑定账号）。
///
/// 职责边界：
/// - 启动阶段调用 [warmUp] 预热磁盘值到内存，保证同步读取 [currentBaseUrl]；
/// - 未配置自定义地址（或磁盘值异常损坏）时安全回退至编译期 [RuntimeConfig.apiBaseUrl]；
/// - [save] 先经 [ServerUrlValidator.validateOrigin] 严格校验并规范化 origin 再落盘；
/// - [reset] 清除自定义覆盖并恢复编译期默认地址。
class ServerConfigStore {
  ServerConfigStore._();

  /// SharedPreferences 持久化键。
  static const String storageKey = 'nm_server_base_url';

  static String? _customBaseUrl;

  /// 编译期默认地址（经规范化；若编译参数本身非法则回退本地默认地址）。
  static String get defaultBaseUrl {
    try {
      return ServerUrlValidator.validateOrigin(RuntimeConfig.apiBaseUrl);
    } on ServerUrlException {
      return 'http://127.0.0.1:8080';
    }
  }

  /// 当前生效的规范化服务器 origin。
  static String get currentBaseUrl => _customBaseUrl ?? defaultBaseUrl;

  /// 当前是否使用了用户自定义服务器地址。
  static bool get isCustom => _customBaseUrl != null;

  /// 当前生效地址是否为明文 `http://`。
  static bool get isCleartext =>
      ServerUrlValidator.isCleartextOrigin(currentBaseUrl);

  /// 判断规范化 origin 是否指向本机回环（`localhost` / `127.0.0.1` / `[::1]`）。
  static bool isLoopbackOrigin(String origin) {
    final normalized = _normalizeOrRaw(origin);
    final uri = Uri.tryParse(normalized);
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    return host == 'localhost' || host == '127.0.0.1' || host == '::1';
  }

  /// 是否属于非本机明文 `http://`（如 RFC1918 局域网 / Tailscale / IPv6 ULA），
  /// UI 需对这类地址明示安全提示。
  static bool isNonLoopbackCleartextOrigin(String origin) =>
      ServerUrlValidator.isCleartextOrigin(origin) && !isLoopbackOrigin(origin);

  /// 计算规范化 origin 的稳定 16 位十六进制 SHA-256 哈希前缀，用于跨服隔离命名空间。
  static String originHash([String? origin]) {
    final normalized = _normalizeOrRaw(origin ?? currentBaseUrl);
    return _sha256HexPrefix(utf8.encode(normalized), hexChars: 16);
  }

  static String _normalizeOrRaw(String origin) {
    try {
      return ServerUrlValidator.validateOrigin(origin);
    } on ServerUrlException {
      return origin.trim().toLowerCase();
    }
  }

  /// 启动预热：从磁盘读取已保存的自定义地址；若损坏或不满足当前护栏则清理回退默认。
  static Future<String> warmUp() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(storageKey);
      if (stored == null || stored.trim().isEmpty) {
        _customBaseUrl = null;
        return currentBaseUrl;
      }
      try {
        final normalized = ServerUrlValidator.validateOrigin(stored);
        _customBaseUrl = normalized;
        if (normalized != stored) {
          await prefs.setString(storageKey, normalized);
        }
      } on ServerUrlException {
        _customBaseUrl = null;
        await prefs.remove(storageKey);
      }
    } catch (_) {
      _customBaseUrl = null;
    }
    return currentBaseUrl;
  }

  /// 校验并持久化自定义服务器地址，返回规范化后的 origin。
  ///
  /// 地址非法时抛出 [ServerUrlException] 且不改动既有配置。
  static Future<String> save(String rawUrl) async {
    final normalized = ServerUrlValidator.validateOrigin(rawUrl);
    final prefs = await SharedPreferences.getInstance();
    final ok = await prefs.setString(storageKey, normalized);
    if (!ok) {
      throw const ServerUrlException('保存服务器地址失败，请重试');
    }
    _customBaseUrl = normalized;
    return normalized;
  }

  /// 清除自定义地址并恢复编译期默认地址，返回恢复后的 origin。
  static Future<String> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(storageKey);
    _customBaseUrl = null;
    return currentBaseUrl;
  }

  /// 比对任意地址与当前生效地址是否为同一服务器（按规范化 origin 比对）。
  static bool isSameAsCurrent(String rawUrl) =>
      ServerUrlValidator.isSameOrigin(rawUrl, currentBaseUrl);

  /// 仅测试用：重置内存态，强制下一次 [warmUp] 重读磁盘。
  static void clearMemory() {
    _customBaseUrl = null;
  }

  /// 纯 Dart FIPS 180-4 SHA-256（无额外依赖，确定性产出短哈希前缀）。
  static String _sha256HexPrefix(List<int> input, {int hexChars = 16}) {
    const k = <int>[
      0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
      0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
      0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
      0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
      0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
      0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
      0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
      0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
      0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
      0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
      0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ];
    var h0 = 0x6a09e667;
    var h1 = 0xbb67ae85;
    var h2 = 0x3c6ef372;
    var h3 = 0xa54ff53a;
    var h4 = 0x510e527f;
    var h5 = 0x9b05688c;
    var h6 = 0x1f83d9ab;
    var h7 = 0x5be0cd19;

    final bitLen = input.length * 8;
    final paddedLen = ((input.length + 9 + 63) ~/ 64) * 64;
    final msg = Uint8List(paddedLen);
    msg.setRange(0, input.length, input);
    msg[input.length] = 0x80;
    final bd = ByteData.view(msg.buffer);
    bd.setUint32(paddedLen - 8, (bitLen ~/ 0x100000000) & 0xffffffff, Endian.big);
    bd.setUint32(paddedLen - 4, bitLen & 0xffffffff, Endian.big);

    int rotr(int x, int n) => ((x >>> n) | (x << (32 - n))) & 0xffffffff;
    final w = Uint32List(64);
    for (var offset = 0; offset < paddedLen; offset += 64) {
      for (var i = 0; i < 16; i++) {
        w[i] = bd.getUint32(offset + i * 4, Endian.big);
      }
      for (var i = 16; i < 64; i++) {
        final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }
      var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
      for (var i = 0; i < 64; i++) {
        final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final t1 = (h + s1 + ch + k[i] + w[i]) & 0xffffffff;
        final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final t2 = (s0 + maj) & 0xffffffff;
        h = g;
        g = f;
        f = e;
        e = (d + t1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (t1 + t2) & 0xffffffff;
      }
      h0 = (h0 + a) & 0xffffffff;
      h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff;
      h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff;
      h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff;
      h7 = (h7 + h) & 0xffffffff;
    }

    final buf = StringBuffer();
    for (final v in [h0, h1, h2, h3, h4, h5, h6, h7]) {
      buf.write(v.toRadixString(16).padLeft(8, '0'));
    }
    return buf.toString().substring(0, hexChars);
  }
}
