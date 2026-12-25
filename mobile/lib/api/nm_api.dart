import '../core/auth_store.dart';
import '../core/nm_client.dart';
import '../core/nm_exception.dart';

/// 登录接口。对应 `frontend/src/api/auth.js`。
class AuthApi {
  AuthApi(this._client);

  final NmClient _client;

  /// `POST /auth/mobile/login`
  Future<Map<String, dynamic>> loginByMobile(
    String mobile, {
    String? password,
  }) async {
    final payload = <String, dynamic>{'mobile': mobile};
    if (password != null && password.isNotEmpty) {
      payload['password'] = password;
    }
    final data = await _client.request<Map<String, dynamic>>(
      '/auth/mobile/login',
      method: 'POST',
      data: payload,
    );
    return data;
  }
}

/// 数据来源统计。口径为**来源关系数**，不是去重群组数。
class SourceStats {
  const SourceStats({required this.sourceCount, required this.monitoringEnabledCount});

  final int sourceCount;
  final int monitoringEnabledCount;
}

class GroupSourcesApi {
  GroupSourcesApi(this._client);

  final NmClient _client;

  Future<SourceStats> fetchStats() async {
    final data = await _client.request<Map<String, dynamic>>('/group-sources');
    final stats = data['stats'];
    if (stats is! Map) {
      throw NmException('来源统计为空');
    }
    final sourceCount = stats['sourceCount'];
    final enabled = stats['monitoringEnabledCount'];

    // 与 H5 同一校验口径：两个值均为非负整数，且开启数不大于总数。
    // 非法值必须进错误态，**不能**静默降级成 0——否则接口异常会伪装成
    // “尚无数据来源”，看起来像页面正常但没数据。
    final valid = sourceCount is int &&
        enabled is int &&
        sourceCount >= 0 &&
        enabled >= 0 &&
        enabled <= sourceCount;
    if (!valid) {
      throw NmException('来源统计非法');
    }

    return SourceStats(sourceCount: sourceCount, monitoringEnabledCount: enabled);
  }
}

/// 应用启动时需要的会话能力。
class SessionApi {
  SessionApi({AuthStore? authStore}) : _authStore = authStore ?? AuthStore.instance;

  final AuthStore _authStore;

  Future<bool> hasLoginUser() => _authStore.hasLoginUser();
  Future<void> logout() => _authStore.clearLoginUser();
}
