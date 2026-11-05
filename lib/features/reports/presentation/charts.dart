import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/utils/money.dart';

double _niceStep(double raw) {
  if (raw <= 0) return 1;
  final exp = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final f = raw / exp;
  final nice = f <= 1
      ? 1
      : f <= 2
          ? 2
          : f <= 5
              ? 5
              : 10;
  return nice * exp;
}

String _compactPeso(int centavos) {
  final pesos = centavos / 100;
  if (pesos >= 1000000) {
    final m = pesos / 1000000;
    return '₱${m.toStringAsFixed(m >= 10 || m % 1 == 0 ? 0 : 1)}M';
  } else if (pesos >= 1000) {
    final k = pesos / 1000;
    return '₱${k.toStringAsFixed(k >= 10 || k % 1 == 0 ? 0 : 1)}k';
  } else {
    return '₱${pesos.toStringAsFixed(0)}';
  }
}

String _compactAxisValue(double pesos) {
  if (pesos >= 1000000) {
    final m = pesos / 1000000;
    return '${m.toStringAsFixed(m % 1 == 0 ? 0 : 1)}M';
  } else if (pesos >= 1000) {
    final k = pesos / 1000;
    return '${k.toStringAsFixed(k % 1 == 0 ? 0 : 1)}k';
  } else {
    return pesos.toStringAsFixed(0);
  }
}

/// Interactive bar chart of peso values (inputs in centavos).
/// Tap or drag across bars to inspect exact Peso sales for any period slot.
class BarChart extends StatefulWidget {
  const BarChart({
    super.key,
    required this.labels,
    required this.centavos,
    this.color = const Color(0xFF5E0B0F),
  });

  final List<String> labels;
  final List<int> centavos;
  final Color color;

  @override
  State<BarChart> createState() => _BarChartState();
}

class _BarChartState extends State<BarChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant BarChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.labels != widget.labels ||
        oldWidget.centavos != widget.centavos) {
      _selectedIndex = null;
    }
  }

  void _handleTouch(Offset localPos, double width, {bool toggle = false}) {
    if (widget.centavos.isEmpty) return;
    const left = 52.0;
    final chartW = width - left;
    if (chartW <= 0 || localPos.dx < left) return;
    final slot = chartW / widget.centavos.length;
    final idx =
        ((localPos.dx - left) ~/ slot).clamp(0, widget.centavos.length - 1);
    if (toggle && _selectedIndex == idx) {
      HapticFeedback.selectionClick();
      setState(() => _selectedIndex = null);
    } else if (_selectedIndex != idx) {
      HapticFeedback.selectionClick();
      setState(() => _selectedIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final sel = _selectedIndex != null &&
                _selectedIndex! < widget.centavos.length &&
                _selectedIndex! < widget.labels.length
            ? _selectedIndex
            : null;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _handleTouch(
                d.localPosition,
                constraints.maxWidth,
                toggle: true,
              ),
              onHorizontalDragUpdate: (d) => _handleTouch(
                d.localPosition,
                constraints.maxWidth,
              ),
              child: CustomPaint(
                painter: _BarPainter(
                  widget.labels,
                  widget.centavos,
                  widget.color,
                  selectedIndex: sel,
                ),
                size: Size.infinite,
              ),
            ),
            if (sel != null)
              Positioned(
                top: -4,
                right: 0,
                child: Material(
                  color: const Color(0xFF5E0B0F),
                  borderRadius: BorderRadius.circular(12),
                  elevation: 3,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _selectedIndex = null),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${widget.labels[sel]}: ${formatPeso(widget.centavos[sel])}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.close_rounded,
                            size: 13,
                            color: Colors.white70,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter(
    this.labels,
    this.values,
    this.color, {
    this.selectedIndex,
  });

  final List<String> labels;
  final List<int> values;
  final Color color;
  final int? selectedIndex;

  void _text(
    Canvas c,
    String t,
    Offset o, {
    bool center = false,
    bool right = false,
    double size = 11,
    FontWeight weight = FontWeight.normal,
    Color color = Colors.black87,
  }) {
    final tp = TextPainter(
        text: TextSpan(
            text: t,
            style: TextStyle(
              fontSize: size,
              fontWeight: weight,
              color: color,
            )),
        textDirection: TextDirection.ltr)
      ..layout();
    final dx = center
        ? o.dx - tp.width / 2
        : right
            ? o.dx - tp.width
            : o.dx;
    tp.paint(c, Offset(dx, o.dy - (right ? tp.height / 2 : 0)));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = 52.0, bottom = 30.0, top = 26.0;
    final maxPesos = values.isEmpty ? 0 : values.reduce(math.max) / 100;
    final step = _niceStep(maxPesos / 4);
    const ticks = 4;
    final axisMax = step * ticks;
    final h = size.height - bottom - top;
    final w = size.width - left;
    final grid = Paint()
      ..color = Colors.black.withValues(alpha: 0.08)
      ..strokeWidth = 1;

    for (var i = 0; i <= ticks; i++) {
      final y = top + h - (h * i / ticks);
      canvas.drawLine(Offset(left, y), Offset(size.width, y), grid);
      _text(
        canvas,
        _compactAxisValue(step * i),
        Offset(left - 8, y),
        right: true,
        size: 10.5,
        weight: FontWeight.w600,
        color: Colors.black54,
      );
    }

    if (values.isEmpty || w <= 0) return;
    final slot = w / values.length;
    final barW = slot * (values.length > 6 ? .58 : .74);

    for (var i = 0; i < values.length; i++) {
      final isSelected = selectedIndex == i;
      final bh = axisMax == 0 ? 0.0 : h * (values[i] / 100) / axisMax;
      final x = left + slot * i + (slot - barW) / 2;

      final barColor = isSelected
          ? const Color(0xFFE8963F)
          : (selectedIndex != null ? color.withValues(alpha: 0.55) : color);
      final paint = Paint()..color = barColor;

      if (isSelected) {
        final highlightBg = Paint()
          ..color = const Color(0xFFE8963F).withValues(alpha: 0.12);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(left + slot * i + 2, top, slot - 4, h),
            const Radius.circular(8),
          ),
          highlightBg,
        );
      }

      // Draw bar with smooth rounded top corners
      canvas.drawRRect(
          RRect.fromRectAndCorners(
              Rect.fromLTWH(x, top + h - bh, barW, bh),
              topLeft: const Radius.circular(8),
              topRight: const Radius.circular(8)),
          paint);

      // Value label centered directly above the bar
      _text(
        canvas,
        _compactPeso(values[i]),
        Offset(x + barW / 2, top + h - bh - 15),
        center: true,
        size: isSelected ? 10.5 : 9.5,
        weight: isSelected ? FontWeight.w900 : FontWeight.w700,
        color: isSelected ? const Color(0xFFB45309) : color,
      );

      // X-axis label with clear padding below the baseline
      if (i < labels.length) {
        _text(
          canvas,
          labels[i],
          Offset(x + barW / 2, top + h + 8),
          center: true,
          size: 10.5,
          weight: isSelected ? FontWeight.w800 : FontWeight.w600,
          color: isSelected ? const Color(0xFF5E0B0F) : Colors.black87,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BarPainter o) =>
      o.values != values ||
      o.labels != labels ||
      o.color != color ||
      o.selectedIndex != selectedIndex;
}

/// Interactive Donut chart; [shares] are relative sizes with center metrics support.
class DonutChart extends StatelessWidget {
  const DonutChart({
    super.key,
    required this.shares,
    required this.colors,
    this.centerLabel,
    this.centerValue,
    this.highlightedIndex,
    this.onSegmentTap,
  });

  final List<int> shares;
  final List<Color> colors;
  final String? centerLabel;
  final String? centerValue;
  final int? highlightedIndex;
  final ValueChanged<int?>? onSegmentTap;

  int? _hitTestSegment(Offset localPos, double diameter) {
    final total = shares.fold(0, (a, b) => a + b);
    if (total <= 0) return null;
    final center = Offset(diameter / 2, diameter / 2);
    final delta = localPos - center;
    final dist = delta.distance;
    if (dist < diameter * 0.18 || dist > diameter * 0.52) return null;

    var angle = math.atan2(delta.dy, delta.dx) + math.pi / 2;
    if (angle < 0) angle += 2 * math.pi;

    var acc = 0.0;
    for (var i = 0; i < shares.length; i++) {
      final sweep = 2 * math.pi * shares[i] / total;
      if (angle >= acc && angle <= acc + sweep) {
        return i;
      }
      acc += sweep;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final diameter = math.min(constraints.maxWidth, constraints.maxHeight);
      return Center(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: onSegmentTap == null
              ? null
              : (d) {
                  final hit = _hitTestSegment(d.localPosition, diameter);
                  HapticFeedback.selectionClick();
                  onSegmentTap!(hit == highlightedIndex ? null : hit);
                },
          child: SizedBox(
            width: diameter,
            height: diameter,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  painter: _DonutPainter(
                    shares,
                    colors,
                    highlightedIndex: highlightedIndex,
                  ),
                  size: Size(diameter, diameter),
                ),
                if (centerValue != null || centerLabel != null)
                  Padding(
                    padding: EdgeInsets.all(diameter * 0.24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (centerValue != null)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              centerValue!,
                              style: GoogleFonts.leagueSpartan(
                                fontSize: diameter * 0.19,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF332020),
                                height: 1.0,
                              ),
                            ),
                          ),
                        if (centerLabel != null) ...[
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              centerLabel!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: diameter * 0.08,
                                fontWeight: FontWeight.w600,
                                color: Colors.black54,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.shares, this.colors, {this.highlightedIndex});

  final List<int> shares;
  final List<Color> colors;
  final int? highlightedIndex;

  @override
  void paint(Canvas canvas, Size size) {
    final total = shares.fold(0, (a, b) => a + b);
    if (total == 0) return;
    final d = math.min(size.width, size.height);
    final baseStroke = d * .23;
    final rect = Rect.fromCenter(
        center: size.center(Offset.zero),
        width: d - baseStroke - 6,
        height: d - baseStroke - 6);
    var start = -math.pi / 2;
    for (var i = 0; i < shares.length; i++) {
      final isHighlighted = highlightedIndex == i;
      final sweep = 2 * math.pi * shares[i] / total;
      final baseColor = colors[i % colors.length];
      final paintColor = highlightedIndex != null && !isHighlighted
          ? baseColor.withValues(alpha: 0.45)
          : baseColor;
      canvas.drawArc(
          rect,
          start,
          sweep,
          false,
          Paint()
            ..color = paintColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = isHighlighted ? baseStroke + 6 : baseStroke);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter o) =>
      o.shares != shares ||
      o.colors != colors ||
      o.highlightedIndex != highlightedIndex;
}
