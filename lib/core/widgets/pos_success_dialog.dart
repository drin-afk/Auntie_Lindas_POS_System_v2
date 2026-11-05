import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';
import 'product_image_view.dart';

/// Professional POS Success popup dialog for inventory restocking,
/// product creation, catalog updates, and product removal.
class PosSuccessDialog extends StatelessWidget {
  const PosSuccessDialog({
    super.key,
    required this.title,
    required this.badgeText,
    required this.productName,
    this.imageAsset,
    this.highlight,
    this.details = const [],
    this.buttonText = 'Done',
    this.icon = Icons.check_rounded,
    this.highlightIcon = Icons.inventory_2_outlined,
    this.accentColor = const Color(0xFF2E7D32),
    this.badgeBgColor = const Color(0xFFE8F5E9),
    this.badgeTextColor = const Color(0xFF1B5E20),
  });

  final String title;
  final String badgeText;
  final String productName;
  final String? imageAsset;
  final String? highlight;
  final List<String> details;
  final String buttonText;
  final IconData icon;
  final IconData highlightIcon;
  final Color accentColor;
  final Color badgeBgColor;
  final Color badgeTextColor;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFFFFF9F5),
      elevation: 12,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: const BorderSide(color: Color(0xFFD99A5B), width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Success Icon with soft halo
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: .12),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: accentColor,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon,
                      color: Colors.white,
                      size: 34,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Category / Status Badge Pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                decoration: BoxDecoration(
                  color: badgeBgColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: accentColor.withValues(alpha: .35),
                  ),
                ),
                child: Text(
                  badgeText.toUpperCase(),
                  style: TextStyle(
                    color: badgeTextColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Main Title
              Text(
                title,
                textAlign: TextAlign.center,
                style: GoogleFonts.leagueSpartan(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppColors.maroon,
                ),
              ),
              const SizedBox(height: 16),

              // Product Card Preview
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFEADBCE)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .04),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    // Product Photo
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: ProductImageView(
                        imagePath: imageAsset,
                        width: 58,
                        height: 58,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            productName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.leagueSpartan(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.maroon,
                            ),
                          ),
                          if (highlight != null) ...[
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: badgeBgColor,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    highlightIcon,
                                    size: 13,
                                    color: accentColor,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      highlight!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: badgeTextColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Detail bullets if provided
              if (details.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF3EC),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      for (int i = 0; i < details.length; i++) ...[
                        Row(
                          children: [
                            const Icon(
                              Icons.check_circle_outline_rounded,
                              size: 15,
                              color: Color(0xFF4F6B12),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                details[i],
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.brown,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (i < details.length - 1) const SizedBox(height: 5),
                      ],
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 20),

              // Action Button
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.maroon,
                    foregroundColor: Colors.white,
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.done_rounded, size: 20),
                  label: Text(
                    buttonText,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the professional POS Success Dialog.
Future<void> showPosSuccessDialog({
  required BuildContext context,
  required String title,
  required String badgeText,
  required String productName,
  String? imageAsset,
  String? highlight,
  List<String> details = const [],
  String buttonText = 'Done',
  IconData icon = Icons.check_rounded,
  IconData highlightIcon = Icons.inventory_2_outlined,
  Color accentColor = const Color(0xFF2E7D32),
  Color badgeBgColor = const Color(0xFFE8F5E9),
  Color badgeTextColor = const Color(0xFF1B5E20),
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => PosSuccessDialog(
      title: title,
      badgeText: badgeText,
      productName: productName,
      imageAsset: imageAsset,
      highlight: highlight,
      details: details,
      buttonText: buttonText,
      icon: icon,
      highlightIcon: highlightIcon,
      accentColor: accentColor,
      badgeBgColor: badgeBgColor,
      badgeTextColor: badgeTextColor,
    ),
  );
}
