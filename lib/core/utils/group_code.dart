abstract final class GroupCode {
  static const int minLength = 4;
  static const int maxLength = 12;

  static String normalize(String value) =>
      value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static bool isValid(String value) {
    final String code = normalize(value);
    return code.length >= minLength && code.length <= maxLength;
  }
}
