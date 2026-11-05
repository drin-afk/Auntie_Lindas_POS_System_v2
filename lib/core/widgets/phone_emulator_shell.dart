import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// Standard mobile & tablet viewport presets for testing phone UI inside
/// desktop or tablet windows without installing an APK.
enum PhoneSimulatorPreset {
  iPhone15Pro('iPhone 15 Pro', Size(393, 852), true),
  galaxyS24('Samsung Galaxy S24', Size(360, 780), true),
  pixel8('Google Pixel 8', Size(412, 915), true),
  iPhoneSE('Compact Phone (SE)', Size(375, 667), true),
  iPadMini('Tablet (iPad Mini)', Size(1024, 768), false);

  const PhoneSimulatorPreset(
    this.label,
    this.logicalSize,
    this.isPhoneFrame,
  );

  final String label;
  final Size logicalSize;
  final bool isPhoneFrame;
}

class PhoneSimulatorState {
  const PhoneSimulatorState({
    this.enabled = false,
    this.preset = PhoneSimulatorPreset.iPhone15Pro,
    this.isLandscape = false,
  });

  final bool enabled;
  final PhoneSimulatorPreset preset;
  final bool isLandscape;

  Size get activeSize {
    final base = preset.logicalSize;
    if (isLandscape) {
      return Size(base.height, base.width);
    }
    return base;
  }

  PhoneSimulatorState copyWith({
    bool? enabled,
    PhoneSimulatorPreset? preset,
    bool? isLandscape,
  }) {
    return PhoneSimulatorState(
      enabled: enabled ?? this.enabled,
      preset: preset ?? this.preset,
      isLandscape: isLandscape ?? this.isLandscape,
    );
  }
}

final phoneSimulatorProvider = StateProvider<PhoneSimulatorState>(
  (_) => const PhoneSimulatorState(),
);

/// Wraps the POS application with an interactive, zero-overhead **In-App Phone
/// Emulator Frame** when enabled, plus a floating bottom-left toggle pill on
/// wide/desktop screens (`>= 760px`) so you can instantly preview and test exact
/// phone resolutions (`360x780`, `393x852`, `412x915`, portrait/landscape)
/// without having to compile and download an APK to your physical phone.
class PhoneEmulatorShell extends ConsumerWidget {
  const PhoneEmulatorShell({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sim = ref.watch(phoneSimulatorProvider);
    final hostMedia = MediaQuery.of(context);
    final isDesktopOrWideHost = hostMedia.size.width >= 760;

    // On a real physical phone (<760px host) when simulator is off, render pure child
    if (!sim.enabled && !isDesktopOrWideHost) {
      return child;
    }

    if (!sim.enabled) {
      return Stack(
        alignment: Alignment.bottomLeft,
        children: [
          child,
          Positioned(
            left: 14,
            bottom: 14,
            child: _FloatingEmulatorToggleButton(
              isActive: false,
              onTap: () {
                HapticFeedback.lightImpact();
                ref.read(phoneSimulatorProvider.notifier).state =
                    sim.copyWith(enabled: true);
              },
            ),
          ),
        ],
      );
    }

    final targetSize = sim.activeSize;

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        color: const Color(0xFF1A110E),
        child: Column(
          children: [
            // Top Simulator Control Bar
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF281915),
                border: Border(
                  bottom: BorderSide(
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AppColors.orange.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.smartphone_rounded,
                            color: AppColors.orange,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Live Phone Emulator Preview',
                          style: GoogleFonts.leagueSpartan(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${targetSize.width.toInt()} × ${targetSize.height.toInt()} px',
                            style: const TextStyle(
                              color: Color(0xFFFFCC80),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final preset in PhoneSimulatorPreset.values)
                          _PresetChip(
                            label: preset.label,
                            selected: sim.preset == preset,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ref.read(phoneSimulatorProvider.notifier).state =
                                  sim.copyWith(preset: preset);
                            },
                          ),
                        const SizedBox(width: 4),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: 0.28),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            minimumSize: const Size(0, 34),
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            ref.read(phoneSimulatorProvider.notifier).state =
                                sim.copyWith(isLandscape: !sim.isLandscape);
                          },
                          icon: Icon(
                            sim.isLandscape
                                ? Icons.stay_current_portrait_rounded
                                : Icons.stay_current_landscape_rounded,
                            size: 15,
                          ),
                          label: Text(
                            sim.isLandscape ? 'Portrait' : 'Rotate',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.maroon,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            minimumSize: const Size(0, 34),
                          ),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            ref.read(phoneSimulatorProvider.notifier).state =
                                sim.copyWith(enabled: false);
                          },
                          icon: const Icon(Icons.fullscreen_rounded, size: 16),
                          label: const Text(
                            'Exit Phone View',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // Centered Interactive Phone Bezel & Viewport
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: Container(
                      width: targetSize.width + 24,
                      height: targetSize.height + 24,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0E0E10),
                        borderRadius: BorderRadius.circular(
                          sim.preset.isPhoneFrame ? 44 : 28,
                        ),
                        border: Border.all(
                          color: const Color(0xFF4E382E),
                          width: 3,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black87,
                            blurRadius: 32,
                            offset: Offset(0, 14),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          sim.preset.isPhoneFrame ? 32 : 18,
                        ),
                        child: SizedBox(
                          width: targetSize.width,
                          height: targetSize.height,
                          child: MediaQuery(
                            data: hostMedia.copyWith(
                              size: targetSize,
                              padding: EdgeInsets.only(
                                top: sim.preset.isPhoneFrame && !sim.isLandscape
                                    ? 28
                                    : 12,
                                bottom: sim.preset.isPhoneFrame ? 10 : 6,
                              ),
                            ),
                            child: Stack(
                              children: [
                                Positioned.fill(child: child),
                                // Simulated Phone Status Bar / Dynamic Island
                                if (sim.preset.isPhoneFrame && !sim.isLandscape)
                                  Positioned(
                                    top: 6,
                                    left: 0,
                                    right: 0,
                                    child: IgnorePointer(
                                      child: Center(
                                        child: Container(
                                          width: 96,
                                          height: 18,
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(
                                              alpha: 0.78,
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FloatingEmulatorToggleButton extends StatelessWidget {
  const _FloatingEmulatorToggleButton({
    required this.isActive,
    required this.onTap,
  });

  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF281915).withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: AppColors.orange.withValues(alpha: 0.75),
              width: 1.4,
            ),
            boxShadow: const [
              BoxShadow(
                color: Colors.black38,
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.smartphone_rounded,
                color: AppColors.orange,
                size: 16,
              ),
              SizedBox(width: 6),
              Text(
                'Phone Preview',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.orange
                : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? AppColors.orange
                  : Colors.white.withValues(alpha: 0.18),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? const Color(0xFF281915) : Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}
