/// NeverMiss 客户端统一错误。
///
/// 文案直接来自后端 `Result.msg`，不在这里重新发明提示语——后端已经给出
/// 可读的中文原因（例如“手机号格式不正确”），前端拼一句更泛的反而丢失信息。
class NmException implements Exception {
  NmException(this.message, {this.code});

  final String message;
  final int? code;

  @override
  String toString() => message;
}
