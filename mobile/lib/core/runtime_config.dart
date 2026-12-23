/// 运行时配置。对应 `frontend/src/utils/runtime.js` 的 `getApiBaseUrl`。
///
/// 通过 `--dart-define=NM_API_BASE_URL=...` 覆盖，默认值与 H5 版一致。
class RuntimeConfig {
  RuntimeConfig._();

  static const String apiBaseUrl = String.fromEnvironment(
    'NM_API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8080',
  );
}
