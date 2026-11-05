import 'dart:async';

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Single-instance "insufficient stock" toast.
///
/// Rendered in the root [Overlay] so it always appears above dialogs
/// (e.g. the product pop-up). Repeated triggers while the toast is visible
/// do NOT stack additional alerts — the existing one is simply kept on
/// screen a little longer.
class StockAlert {
  StockAlert._();

  static OverlayEntry? _entry;
  static Timer? _timer;
  static final ValueNotifier<_StockAlertData?> _data = ValueNotifier(null);

  static const _visibleFor = Duration(milliseconds: 2600);

  static void show(
    BuildContext context, {
    required String productName,
    required int available,
    String? title,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    _data.value = _StockAlertData(
      title: title ?? (available <= 0 ? 'Out of Stock' : 'Insufficient Stock'),
      productName: productName,
      available: available,
    );

    // Already visible → just refresh contents and extend timer (no stacking).
    if (_entry == null) {
      _entry = OverlayEntry(
        builder: (_) => _StockAlertToast(data: _data, onDismiss: dismiss),
      );
      overlay.insert(_entry!);
    }

    _timer?.cancel();
    _timer = Timer(_visibleFor, dismiss);
  }

  static void dismiss() {
    _timer?.cancel();
    _timer = null;
    _entry?.remove();
    _entry = null;
  }
}

class _StockAlertData {
  const _StockAlertData({
    required this.title,
    required this.productName,
    required this.available,
  });

  final String title;
  final String productName;
  final int available;
}

class _StockAlertToast extends StatelessWidget {
  const _StockAlertToast({required this.data, required this.onDismiss});

  final ValueNotifier<_StockAlertData?> data;
  final VoidCallback onDismiss;

  static const _danger = Color(0xFFB3261E);

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 24,
      left: 0,
      right: 0,
      child: SafeArea(
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder: (context, t, child) => Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, -12 * (1 - t)),
                child: child,
              ),
            ),
            child: ValueListenableBuilder<_StockAlertData?>(
              valueListenable: data,
              builder: (context, d, _) {
                if (d == null) return const SizedBox.shrink();
                final detail = d.available <= 0
                    ? 'No remaining stock for ${d.productName}.'
                    : 'Only ${d.available} ${d.available == 1 ? 'piece' : 'pieces'} of ${d.productName} available.';
                return Material(
                  color: Colors.transparent,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 440),
                    margin: const EdgeInsets.symmetric(horizontal: 24),
                    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: const Border(
                        left: BorderSide(color: _danger, width: 5),
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 18,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: _danger.withValues(alpha: .1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.inventory_2_outlined,
                            color: _danger,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                d.title,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.maroon,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                detail,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black87,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Dismiss',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: Colors.black45,
                          ),
                          onPressed: onDismiss,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
