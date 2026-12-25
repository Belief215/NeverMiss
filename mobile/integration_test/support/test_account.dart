/// 集成测试默认使用的合成登录手机号与本地演示口令。
///
/// 如需在本地真机/后端使用其他测试账号，可通过编译参数覆盖：
///   `flutter test integration_test/... --dart-define=NM_TEST_MOBILE=13800138000 --dart-define=NM_TEST_PASSWORD=NeverMiss123!`
const testMobile = String.fromEnvironment(
  'NM_TEST_MOBILE',
  defaultValue: '13800138000',
);

const testPassword = String.fromEnvironment(
  'NM_TEST_PASSWORD',
  defaultValue: 'NeverMiss123!',
);
