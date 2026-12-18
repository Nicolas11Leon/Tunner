/// Enforces exclusive use of `StudioIcon` & `StudioDesignTokens` across new
/// studio UI modules without raw `Icons.` or hardcoded `Color(0x...)` literals.
class StudioDesignSystemComplianceAudit {
  const StudioDesignSystemComplianceAudit._();

  static final RegExp _rawIconPattern = RegExp(r'\bIcons\.[A-Za-z0-9_]+');
  static final RegExp _rawColorPattern = RegExp(r'Color\(0x[0-9A-Fa-f]{6,8}\)');

  static List<String> findViolations(String source) {
    final issues = <String>[];
    if (_rawIconPattern.hasMatch(source)) {
      issues.add('Raw Material Icons.* usage detected; use StudioIcon.');
    }
    if (_rawColorPattern.hasMatch(source)) {
      issues.add('Hardcoded Color(0x...) detected; use StudioDesignTokens.');
    }
    return issues;
  }
}
