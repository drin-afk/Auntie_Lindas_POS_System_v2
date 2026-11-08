// ============================================================================
// FINANCIAL PRECISION ENGINE (INTEGER CENTAVOS)
// ============================================================================
// Client Explanation:
// Standard decimal/floating-point numbers (`double`) cause rounding errors in
// financial apps (e.g., 0.1 + 0.2 = 0.30000000000000004). To guarantee 100%
// peso-and-centavo accuracy across checkouts, discounts, and refunds, all money
// in Auntie Linda's POS is stored as whole integer centavos (₱1.00 = 100 centavos).
// ============================================================================

/// Formats an integer amount in centavos (minor units) as Philippine Peso (`₱1,234.56`).
/// Never uses floating-point arithmetic for financial calculations.
String formatPeso(int centavos) {
  // Step 1: Check if the amount is negative and take the absolute integer value.
  final negative = centavos < 0;
  final abs = centavos.abs();

  // Step 2: Use integer division (~/) to get whole Pesos, and modulo (%) to get the 2-digit centavos.
  final pesos = abs ~/ 100;
  final cents = (abs % 100).toString().padLeft(2, '0');

  // Step 3: Insert commas every 3 digits (e.g., 1234 -> "1,234") for readable receipts and KPI cards.
  final formattedPesos = pesos.toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => ',',
      );

  // Step 4: Return the formatted Philippine Peso string (e.g., "₱1,234.56").
  return '${negative ? '-' : ''}₱$formattedPesos.$cents';
}

/// Parses a user-entered peso string (e.g. `"1,250.50"`, `"₱ 360"`, `"190"`) into integer centavos.
/// Returns `null` if the input is empty, negative, or malformed.
int? parsePesoToCentavos(String raw) {
  // Step 1: Strip the Peso symbol ('₱'), thousand-separator commas, and extra spaces.
  final cleaned = raw.replaceAll('₱', '').replaceAll(',', '').trim();
  if (cleaned.isEmpty) return null;

  // Step 2: Validate that the string contains whole digits and at most 2 decimal places.
  final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(cleaned);
  if (match == null) return null;

  // Step 3: Parse whole pesos and pad single decimal digits (e.g., ".5" becomes "50" centavos).
  final pesos = int.tryParse(match.group(1)!);
  if (pesos == null) return null;
  final fracStr = (match.group(2) ?? '').padRight(2, '0');
  final cents = int.parse(fracStr);

  // Step 4: Combine into exact integer centavos (e.g., ₱180.50 -> 180 * 100 + 50 = 18050).
  return pesos * 100 + cents;
}
