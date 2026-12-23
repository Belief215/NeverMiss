/// 集成测试默认使用的合成登录手机号。
///
/// 如需在本地真机/后端使用其他测试账号，可通过编译参数覆盖：
///   `flutter test integration_test/... --dart-define=NM_TEST_MOBILE=13800138000`
const testMobile = String.fromEnvironment(
  'NM_TEST_MOBILE',
  defaultValue: '13800138000',
);
