/// 后端 DTO 与视图派生模型统一导出入口。
///
/// 按职责拆分为四个子模块，保持既有 `import '.../models/nm_models.dart'` 零改动兼容。
library;

export 'extracted_item.dart';
export 'nm_formatters.dart';
export 'platform_config.dart';
export 'stats_models.dart';
