/// Formats an integer amount in centavos (minor units) as Philippine Peso (`₱1,234.56`).
/// Never uses floating-point arithmetic for financial calculations.
String formatPeso(int centavos) {
  final negative = centavos < 0;
  final abs = centavos.abs();
  final pesos = abs ~/ 100;
  final cents = (abs % 100).toString().padLeft(2, '0');
  final formattedPesos = pesos.toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => ',',
      );
  return '${negative ? '-' : ''}₱$formattedPesos.$cents';
}

/// Parses a user-entered peso string (e.g. `"1,250.50"`, `"₱ 360"`, `"190"`) into integer centavos.
/// Returns `null` if the input is empty, negative, or malformed.
int? parsePesoToCentavos(String raw) {
  final cleaned = raw.replaceAll('₱', '').replaceAll(',', '').trim();
  if (cleaned.isEmpty) return null;
  final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(cleaned);
  if (match == null) return null;
  final pesos = int.tryParse(match.group(1)!);
  if (pesos == null) return null;
  final fracStr = (match.group(2) ?? '').padRight(2, '0');
  final cents = int.parse(fracStr);
  return pesos * 100 + cents;
}
