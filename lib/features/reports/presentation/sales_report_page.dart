import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/cloud_sync_dialog.dart';
import '../../admin/presentation/admin_rail.dart';
import '../domain/sales_report.dart';
import 'charts.dart';
import 'reports_providers.dart';

const _green = Color(0xFF4F6B12);
const _red = Color(0xFFA52A2A);
const _donutColors = [
  Color(0xFF4F3434),
  Color(0xFFC49A6C),
  Color(0xFFF5B96B),
  Color(0xFFFBDD4E),
];

Future<void> _showReportDatePicker(
    BuildContext context, WidgetRef ref, DateTime currentDate) async {
  final picked = await showDatePicker(
    context: context,
    initialDate: currentDate,
    firstDate: DateTime(2023, 1, 1),
    lastDate: DateTime(2030, 12, 31),
    helpText: 'SELECT SALES REPORT DATE',
    confirmText: 'VIEW SALES',
    cancelText: 'CANCEL',
    builder: (context, child) {
      return Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: Color(0xFF5E0E10), // Bakery maroon
            onPrimary: Colors.white,
            surface: Color(0xFFFFF9F5),
            onSurface: Color(0xFF332020),
            secondary: Color(0xFFE8963F),
          ),
          dialogTheme: const DialogThemeData(
            backgroundColor: Color(0xFFFFF9F5),
          ),
        ),
        child: child!,
      );
    },
  );
  if (picked != null) {
    ref.read(reportSelectedDateProvider.notifier).state =
        DateTime(picked.year, picked.month, picked.day);
  }
}

Future<void> _showReportDateRangePicker(
    BuildContext context, WidgetRef ref, DateTimeRange currentRange) async {
  final picked = await showDateRangePicker(
    context: context,
    initialDateRange: currentRange,
    firstDate: DateTime(2023, 1, 1),
    lastDate: DateTime(2030, 12, 31),
    helpText: 'SELECT CUSTOM SALES DATE RANGE',
    confirmText: 'APPLY RANGE',
    saveText: 'APPLY',
    builder: (context, child) {
      return Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: Color(0xFF5E0E10),
            onPrimary: Colors.white,
            surface: Color(0xFFFFF9F5),
            onSurface: Color(0xFF332020),
            secondary: Color(0xFFE8963F),
          ),
          dialogTheme: const DialogThemeData(
            backgroundColor: Color(0xFFFFF9F5),
          ),
        ),
        child: child!,
      );
    },
  );
  if (picked != null) {
    ref.read(reportCustomRangeProvider.notifier).state = picked;
  }
}

class SalesReportPage extends ConsumerWidget {
  const SalesReportPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(salesReportProvider);
    final period = ref.watch(reportPeriodProvider);
    final selectedDate = ref.watch(reportSelectedDateProvider);
    final customRange = ref.watch(reportCustomRangeProvider);
    final isToday = isSameDay(selectedDate, DateTime.now());
    final isCustom = period == ReportPeriod.custom;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isPhone = constraints.maxWidth < 760;
        final isCompact = constraints.maxWidth < 980;

        final kpi1 = _Kpi(
          'Total Sales',
          formatPeso(r.totalCentavos),
          changeTenths(r.totalCentavos, r.prevTotalCentavos),
          r.period,
          compact: isPhone,
        );
        final kpi2 = _Kpi(
          'Transactions',
          '${r.transactions}',
          changeTenths(r.transactions, r.prevTransactions),
          r.period,
          compact: isPhone,
        );
        final kpi3 = _Kpi(
          'Average Sale',
          formatPeso(r.averageCentavos),
          changeTenths(r.averageCentavos, r.prevAverageCentavos),
          r.period,
          compact: isPhone,
        );
        final kpi4 = _Kpi(
          'Unsold',
          '${r.unsold}',
          changeTenths(r.unsold, r.prevUnsold),
          r.period,
          lowerIsBetter: true,
          compact: isPhone,
        );

        return Scaffold(
          bottomNavigationBar: isPhone
              ? const AdminBottomNavBar(current: 'sales')
              : null,
          body: AppBackground(
            child: SafeArea(
              bottom: !isPhone,
              child: Row(
                children: [
                  if (!isPhone) const AdminRail(current: 'sales'),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        isPhone ? 14 : 40,
                        isPhone ? 12 : 20,
                        isPhone ? 14 : 40,
                        isPhone ? 16 : 24,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isPhone)
                            Row(
                              children: [
                                const CircleAvatar(
                                  radius: 22,
                                  backgroundColor: Colors.white,
                                  backgroundImage:
                                      AssetImage('assets/images/logo.png'),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Sales Report',
                                    style: GoogleFonts.leagueSpartan(
                                      fontSize: 32,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      shadows: const [
                                        Shadow(
                                          blurRadius: 6,
                                          color: Colors.black38,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const CloudSyncStatusPill(
                                  compact: true,
                                  iconOnly: true,
                                ),
                              ],
                            )
                          else ...[
                            const Row(
                              children: [
                                CircleAvatar(
                                  radius: 36,
                                  backgroundColor: Colors.white,
                                  backgroundImage:
                                      AssetImage('assets/images/logo.png'),
                                ),
                                Spacer(),
                                CloudSyncStatusPill(),
                              ],
                            ),
                            const SizedBox(height: 8),
                          ],

                          // Top Row: Title + Period Pills
                          if (isPhone) ...[
                            const SizedBox(height: 8),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (final p in ReportPeriod.values)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: _PeriodChip(
                                        p,
                                        p == period,
                                        () {
                                          HapticFeedback.selectionClick();
                                          ref
                                              .read(
                                                reportPeriodProvider.notifier,
                                              )
                                              .state = p;
                                        },
                                        compact: true,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ] else
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Text(
                                    'Sales Report',
                                    style: GoogleFonts.leagueSpartan(
                                      fontSize: 52,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      shadows: const [
                                        Shadow(
                                          blurRadius: 6,
                                          color: Colors.black38,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                for (final p in ReportPeriod.values)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 8),
                                    child: _PeriodChip(
                                      p,
                                      p == period,
                                      () {
                                        HapticFeedback.selectionClick();
                                        ref
                                            .read(reportPeriodProvider.notifier)
                                            .state = p;
                                      },
                                    ),
                                  ),
                              ],
                            ),
                          const SizedBox(height: 12),

                          // Second Row: Date Filter Badge + Action Presets
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    if (isCustom) {
                                      _showReportDateRangePicker(
                                        context,
                                        ref,
                                        customRange,
                                      );
                                    } else {
                                      _showReportDatePicker(
                                        context,
                                        ref,
                                        selectedDate,
                                      );
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: isPhone ? 10 : 14,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.black.withValues(alpha: 0.40),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: Colors.white
                                            .withValues(alpha: 0.35),
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.calendar_month_rounded,
                                          size: 18,
                                          color: Colors.white,
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            r.dateRange,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w600,
                                              fontSize: isPhone ? 12.5 : 14,
                                              letterSpacing: 0.2,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFE8963F),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                isCustom
                                                    ? 'Adjust Range'
                                                    : 'Choose Date',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              const SizedBox(width: 2),
                                              const Icon(
                                                Icons.arrow_drop_down,
                                                size: 14,
                                                color: Colors.white,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (!isCustom && !isToday) ...[
                                Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      final now = DateTime.now();
                                      ref
                                          .read(
                                            reportSelectedDateProvider.notifier,
                                          )
                                          .state = DateTime(
                                        now.year,
                                        now.month,
                                        now.day,
                                      );
                                    },
                                    borderRadius: BorderRadius.circular(14),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF5E0E10),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: Colors.white
                                              .withValues(alpha: 0.4),
                                          width: 1,
                                        ),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.today_rounded,
                                            size: 15,
                                            color: Colors.white,
                                          ),
                                          SizedBox(width: 4),
                                          Text(
                                            'Today',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              if (isCustom) ...[
                                _buildCustomPresetChip(
                                  label: 'Last 3 Days',
                                  onTap: () {
                                    final now = DateTime.now();
                                    final end = DateTime(
                                        now.year, now.month, now.day);
                                    final start =
                                        end.subtract(const Duration(days: 2));
                                    ref
                                        .read(
                                          reportCustomRangeProvider.notifier,
                                        )
                                        .state = DateTimeRange(
                                      start: start,
                                      end: end,
                                    );
                                  },
                                ),
                                _buildCustomPresetChip(
                                  label: 'Last 7 Days',
                                  onTap: () {
                                    final now = DateTime.now();
                                    final end = DateTime(
                                        now.year, now.month, now.day);
                                    final start =
                                        end.subtract(const Duration(days: 6));
                                    ref
                                        .read(
                                          reportCustomRangeProvider.notifier,
                                        )
                                        .state = DateTimeRange(
                                      start: start,
                                      end: end,
                                    );
                                  },
                                ),
                                _buildCustomPresetChip(
                                  label: '1st–15th Cut-off',
                                  onTap: () {
                                    final now = DateTime.now();
                                    final start =
                                        DateTime(now.year, now.month, 1);
                                    final end =
                                        DateTime(now.year, now.month, 15);
                                    ref
                                        .read(
                                          reportCustomRangeProvider.notifier,
                                        )
                                        .state = DateTimeRange(
                                      start: start,
                                      end: end,
                                    );
                                  },
                                ),
                                _buildCustomPresetChip(
                                  label: '16th–End Cut-off',
                                  onTap: () {
                                    final now = DateTime.now();
                                    final start =
                                        DateTime(now.year, now.month, 16);
                                    final end =
                                        DateTime(now.year, now.month + 1, 0);
                                    ref
                                        .read(
                                          reportCustomRangeProvider.notifier,
                                        )
                                        .state = DateTimeRange(
                                      start: start,
                                      end: end,
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 14),

                          // KPI Cards (2x2 Grid on Compact/Phone, 4-Column Row on Wide)
                          if (isCompact)
                            Column(
                              children: [
                                Row(
                                  children: [
                                    kpi1,
                                    const SizedBox(width: 10),
                                    kpi2,
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    kpi3,
                                    const SizedBox(width: 10),
                                    kpi4,
                                  ],
                                ),
                              ],
                            )
                          else
                            Row(
                              children: [
                                kpi1,
                                const SizedBox(width: 16),
                                kpi2,
                                const SizedBox(width: 16),
                                kpi3,
                                const SizedBox(width: 16),
                                kpi4,
                              ],
                            ),
                          const SizedBox(height: 16),

                          // Charts Section
                          if (isCompact)
                            Column(
                              children: [
                                SizedBox(
                                  height: 290,
                                  child: _Card(
                                    title: 'Sales Trend',
                                    subtitle: 'Tap any bar to inspect sales',
                                    compact: isPhone,
                                    child: BarChart(
                                      labels: r.trendLabels,
                                      centavos: r.trendCentavos,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                SizedBox(
                                  height: isPhone ? 390 : 340,
                                  child: _BestSellers(r, compact: isPhone),
                                ),
                              ],
                            )
                          else
                            SizedBox(
                              height: 360,
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 5,
                                    child: _Card(
                                      title: 'Sales Trend',
                                      subtitle: 'Tap any bar to inspect sales',
                                      child: BarChart(
                                        labels: r.trendLabels,
                                        centavos: r.trendCentavos,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(flex: 7, child: _BestSellers(r)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static Widget _buildCustomPresetChip({
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.35),
              width: 1,
            ),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _PeriodChip extends StatelessWidget {
  const _PeriodChip(
    this.p,
    this.selected,
    this.onTap, {
    this.compact = false,
  });
  final ReportPeriod p;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 14 : 18,
            vertical: compact ? 7 : 10,
          ),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFF5E4040)
                : Colors.white.withValues(alpha: .9),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Text(
            p.label,
            style: TextStyle(
              fontSize: compact ? 14 : 17,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : Colors.black,
            ),
          ),
        ),
      );
}

class _Card extends StatelessWidget {
  const _Card({
    required this.title,
    required this.child,
    this.subtitle,
    this.compact = false,
  });
  final String title;
  final String? subtitle;
  final Widget child;
  final bool compact;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.all(compact ? 16 : 24),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .93),
          borderRadius: BorderRadius.circular(compact ? 22 : 28),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 18 : 20,
                      fontWeight: FontWeight.w700,
                      color: Colors.black,
                    ),
                  ),
                ),
                if (subtitle != null && !compact) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.black45,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (subtitle != null && compact) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.black45,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Expanded(child: child),
          ],
        ),
      );
}

class _Kpi extends StatelessWidget {
  const _Kpi(
    this.title,
    this.value,
    this.tenths,
    this.period, {
    this.lowerIsBetter = false,
    this.compact = false,
  });
  final String title, value;
  final int? tenths;
  final ReportPeriod period;
  final bool lowerIsBetter;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = tenths;
    Widget delta;
    if (t == null || t == 0) {
      delta = Text(
        'No change ${period.comparedTo}',
        maxLines: 1,
        style: const TextStyle(fontSize: 13, color: Colors.black54),
      );
    } else {
      final up = t > 0;
      final good = lowerIsBetter ? !up : up;
      final pct = '${(t.abs() ~/ 10)}.${t.abs() % 10}%';
      delta = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            up ? Icons.arrow_drop_up : Icons.arrow_drop_down,
            color: good ? _green : _red,
            size: 20,
          ),
          Text(
            '$pct ${period.comparedTo}',
            maxLines: 1,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: good ? _green : _red,
            ),
          ),
        ],
      );
    }
    return Expanded(
      child: Container(
        height: compact ? 128 : 168,
        padding: EdgeInsets.fromLTRB(
          compact ? 14 : 18,
          compact ? 12 : 16,
          compact ? 14 : 18,
          compact ? 10 : 12,
        ),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .93),
          borderRadius: BorderRadius.circular(compact ? 22 : 28),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 14.5 : 17,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: GoogleFonts.leagueSpartan(
                  fontSize: compact ? 38 : 50,
                  fontWeight: FontWeight.w800,
                  color: Colors.black,
                ),
              ),
            ),
            const Spacer(),
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: delta,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BestSellers extends StatefulWidget {
  const _BestSellers(this.r, {this.compact = false});
  final SalesReport r;
  final bool compact;

  @override
  State<_BestSellers> createState() => _BestSellersState();
}

class _BestSellersState extends State<_BestSellers> {
  int? _highlightedIdx;

  @override
  void didUpdateWidget(covariant _BestSellers oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.r != widget.r) {
      _highlightedIdx = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.r;
    final top = r.topProduct;
    final totalSoldUnits = r.products.fold(0, (sum, p) => sum + p.unitsSold);
    final sel = _highlightedIdx != null && _highlightedIdx! < r.products.length
        ? r.products[_highlightedIdx!]
        : null;

    return _Card(
      title: 'Best-selling Products',
      subtitle: 'Tap item or slice to inspect',
      compact: widget.compact,
      child: Row(
        children: [
          Expanded(
            flex: 6,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Top selling product is:',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _green,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  top?.name ?? '-',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.leagueSpartan(
                    fontSize: widget.compact ? 22 : 28,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    color: Colors.black,
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (var i = 0; i < r.products.length; i++)
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _highlightedIdx =
                                  _highlightedIdx == i ? null : i;
                            });
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _highlightedIdx == i
                                  ? const Color(0xFFF3E5D8)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 13,
                                  height: 13,
                                  margin: const EdgeInsets.only(right: 8),
                                  decoration: BoxDecoration(
                                    color: _donutColors[i % _donutColors.length],
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    r.products[i].name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: widget.compact ? 12.5 : 14,
                                      fontWeight: _highlightedIdx == i
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: Colors.black87,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Text(
                                      '${r.products[i].unitsSold} pcs (${r.sharePercent(r.products[i])}%)',
                                      maxLines: 1,
                                      style: TextStyle(
                                        fontSize: widget.compact ? 11.5 : 13,
                                        fontWeight: _highlightedIdx == i
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: Colors.black54,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: widget.compact ? 10 : 16),
          Expanded(
            flex: 5,
            child: DonutChart(
              shares: [for (final p in r.products) p.unitsSold],
              colors: _donutColors,
              highlightedIndex: _highlightedIdx,
              onSegmentTap: (idx) => setState(() => _highlightedIdx = idx),
              centerValue: sel != null ? '${sel.unitsSold}' : '$totalSoldUnits',
              centerLabel: sel != null
                  ? '${r.sharePercent(sel)}% Share'
                  : 'Units Sold',
            ),
          ),
        ],
      ),
    );
  }
}
