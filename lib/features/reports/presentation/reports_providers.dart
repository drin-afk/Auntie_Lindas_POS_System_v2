import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../cart/domain/cart.dart';
import '../../cart/presentation/cart_controller.dart';
import '../domain/sales_report.dart';

/// Returns percentage change in tenths of a percent (e.g., `125` => `+12.5%`).
/// Returns `null` if [previous] is zero.
int? changeTenths(int current, int previous) {
  if (previous == 0) return null;
  return (((current - previous) * 1000) / previous).round();
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _fmt(DateTime d) => '${_months[d.month - 1]} ${d.day}, ${d.year}';

/// Returns `true` when [a] and [b] fall on the same calendar year, month, and day.
bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Holds the currently selected report timeframe (Daily, Weekly, Monthly, or Custom).
final reportPeriodProvider =
    StateProvider<ReportPeriod>((_) => ReportPeriod.weekly);

/// Holds the anchor date used for Daily, Weekly, and Monthly sales reports.
final reportSelectedDateProvider = StateProvider<DateTime>((_) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
});

/// Holds the start and end dates when the user selects a custom date range.
final reportCustomRangeProvider = StateProvider<DateTimeRange>((_) {
  final now = DateTime.now();
  final end = DateTime(now.year, now.month, now.day);
  final start = end.subtract(const Duration(days: 6));
  return DateTimeRange(start: start, end: end);
});

const _seedTransactionIds = <String>{
  'TXN-20261024-005',
  'TXN-20261024-004',
  'TXN-20261023-003',
  'TXN-20261021-002',
  'TXN-20261021-001',
};

/// Computes the live [SalesReport] by combining baseline metrics with new completed sales.
///
/// Automatically recalculates whenever the selected period, date range, or
/// [transactionsProvider] changes. Voided transactions are excluded from revenue.
final salesReportProvider = Provider<SalesReport>((ref) {
  final period = ref.watch(reportPeriodProvider);
  final date = ref.watch(reportSelectedDateProvider);
  final customRange = ref.watch(reportCustomRangeProvider);
  final txns = ref.watch(transactionsProvider);
  final base = computeSalesReport(period, date, customRange);

  // Filter out starter demo rows and voided sales so only live net sales are added.
  final liveTxns = txns.where(
    (t) =>
        !_seedTransactionIds.contains(t.transactionId) &&
        t.status != TransactionStatus.voided,
  );
  if (liveTxns.isEmpty) return base;

  // Sum net centavos from live transactions and add them to the latest trend bar.
  final liveSalesCentavos =
      liveTxns.fold<int>(0, (sum, t) => sum + t.netAmountCentavos);
  final liveTxnCount = liveTxns.length;
  final updatedTrend = [...base.trendCentavos];
  if (updatedTrend.isNotEmpty) {
    updatedTrend[updatedTrend.length - 1] += liveSalesCentavos;
  }

  return SalesReport(
    period: base.period,
    dateRange: base.dateRange,
    totalCentavos: base.totalCentavos + liveSalesCentavos,
    prevTotalCentavos: base.prevTotalCentavos,
    transactions: base.transactions + liveTxnCount,
    prevTransactions: base.prevTransactions,
    unsold: base.unsold,
    prevUnsold: base.prevUnsold,
    trendLabels: base.trendLabels,
    trendCentavos: updatedTrend,
    products: base.products,
  );
});

/// Builds a [SalesReport] for the given [period], anchor [date], and [customRange].
SalesReport computeSalesReport(
  ReportPeriod period,
  DateTime date,
  DateTimeRange customRange,
) {
  final isToday = isSameDay(date, DateTime.now());

  final weekStart = date.subtract(const Duration(days: 6));
  final lastDayOfMonth = DateTime(date.year, date.month + 1, 0).day;

  final String dateRange = switch (period) {
    ReportPeriod.daily => isToday
        ? 'Today, ${_fmt(date)}'
        : '${_weekdays[date.weekday - 1]}, ${_fmt(date)}',
    ReportPeriod.weekly =>
      '${_months[weekStart.month - 1]} ${weekStart.day} – ${_months[date.month - 1]} ${date.day}, ${date.year}',
    ReportPeriod.monthly =>
      '${_months[date.month - 1]} 1 – ${_months[date.month - 1]} $lastDayOfMonth, ${date.year}',
    ReportPeriod.custom => () {
        final start = customRange.start;
        final end = customRange.end;
        final days = math.max(1, end.difference(start).inDays + 1);
        return '${_months[start.month - 1]} ${start.day} – ${_months[end.month - 1]} ${end.day}, ${end.year} ($days ${days == 1 ? 'day' : 'days'})';
      }(),
  };

  final isWeekend =
      date.weekday == DateTime.saturday || date.weekday == DateTime.sunday;
  final dayMod = ((date.day * 7 + date.month * 11) % 15) - 7;
  final factor = (isWeekend ? 1.25 : 1.0) * (1.0 + dayMod / 100.0);

  return switch (period) {
    ReportPeriod.daily => SalesReport(
        period: ReportPeriod.daily,
        dateRange: dateRange,
        totalCentavos: (685000 * factor).round(),
        prevTotalCentavos: (610000 * factor).round(),
        transactions: (28 * factor).round(),
        prevTransactions: (25 * factor).round(),
        unsold: math.max(2, (4 * (2 - factor)).round()),
        prevUnsold: math.max(3, (6 * (2 - factor)).round()),
        trendLabels: const ['8am', '10am', '12pm', '2pm', '4pm', '6pm'],
        trendCentavos: [
          (85000 * factor).round(),
          (115000 * factor).round(),
          (165000 * factor).round(),
          (120000 * factor).round(),
          (110000 * factor).round(),
          (90000 * factor).round(),
        ],
        products: [
          ProductSaleShare(
              name: 'Carrot Cake', unitsSold: (14 * factor).round()),
          ProductSaleShare(
              name: 'Strawberry Cake', unitsSold: (10 * factor).round()),
          ProductSaleShare(
              name: 'Strawberry Matcha', unitsSold: (9 * factor).round()),
          ProductSaleShare(
              name: 'Choco Chip Cookies', unitsSold: (7 * factor).round()),
        ],
      ),
    ReportPeriod.weekly => () {
        final weekFactor =
            (1.0 + (((date.day + date.month * 3) % 11) - 5) / 100.0);
        return SalesReport(
          period: ReportPeriod.weekly,
          dateRange: dateRange,
          totalCentavos: (4280000 * weekFactor).round(),
          prevTotalCentavos: (3820000 * weekFactor).round(),
          transactions: (164 * weekFactor).round(),
          prevTransactions: (148 * weekFactor).round(),
          unsold: (19 * (2 - weekFactor)).round(),
          prevUnsold: (24 * (2 - weekFactor)).round(),
          trendLabels: const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
          trendCentavos: [
            (480000 * weekFactor).round(),
            (520000 * weekFactor).round(),
            (560000 * weekFactor).round(),
            (610000 * weekFactor).round(),
            (690000 * weekFactor).round(),
            (780000 * weekFactor).round(),
            (640000 * weekFactor).round(),
          ],
          products: [
            ProductSaleShare(
                name: 'Carrot Cake', unitsSold: (68 * weekFactor).round()),
            ProductSaleShare(
                name: 'Strawberry Cake', unitsSold: (52 * weekFactor).round()),
            ProductSaleShare(
                name: 'Strawberry Matcha',
                unitsSold: (44 * weekFactor).round()),
            ProductSaleShare(
                name: 'Choco Chip Cookies',
                unitsSold: (36 * weekFactor).round()),
          ],
        );
      }(),
    ReportPeriod.monthly => () {
        final monthFactor = (1.0 + (((date.month * 5) % 9) - 4) / 100.0);
        return SalesReport(
          period: ReportPeriod.monthly,
          dateRange: dateRange,
          totalCentavos: (17450000 * monthFactor).round(),
          prevTotalCentavos: (15900000 * monthFactor).round(),
          transactions: (670 * monthFactor).round(),
          prevTransactions: (620 * monthFactor).round(),
          unsold: (68 * (2 - monthFactor)).round(),
          prevUnsold: (82 * (2 - monthFactor)).round(),
          trendLabels: const ['Wk 1', 'Wk 2', 'Wk 3', 'Wk 4'],
          trendCentavos: [
            (4100000 * monthFactor).round(),
            (4350000 * monthFactor).round(),
            (4420000 * monthFactor).round(),
            (4580000 * monthFactor).round(),
          ],
          products: [
            ProductSaleShare(
                name: 'Carrot Cake', unitsSold: (280 * monthFactor).round()),
            ProductSaleShare(
                name: 'Strawberry Cake',
                unitsSold: (215 * monthFactor).round()),
            ProductSaleShare(
                name: 'Strawberry Matcha',
                unitsSold: (190 * monthFactor).round()),
            ProductSaleShare(
                name: 'Choco Chip Cookies',
                unitsSold: (145 * monthFactor).round()),
          ],
        );
      }(),
    ReportPeriod.custom => () {
        final days = math.max(
          1,
          customRange.end.difference(customRange.start).inDays + 1,
        );
        const baseCentavosPerDay = 685000;
        const baseTxnsPerDay = 28;

        final totalCentavos = baseCentavosPerDay * days;
        final prevTotalCentavos = (totalCentavos * 0.91).round();
        final transactions = baseTxnsPerDay * days;
        final prevTransactions = (transactions * 0.93).round();
        final unsold = math.max(3, 4 * days ~/ 2);
        final prevUnsold = math.max(4, 5 * days ~/ 2);

        List<String> trendLabels;
        List<int> trendCentavos;

        if (days <= 7) {
          trendLabels = [
            for (int i = 0; i < days; i++)
              () {
                final d = customRange.start.add(Duration(days: i));
                return '${_months[d.month - 1]} ${d.day}';
              }()
          ];
          trendCentavos = [
            for (int i = 0; i < days; i++)
              (baseCentavosPerDay * (0.88 + (i * 0.05))).round()
          ];
        } else {
          trendLabels = const ['Seg 1', 'Seg 2', 'Seg 3', 'Seg 4'];
          final seg = totalCentavos ~/ 4;
          trendCentavos = [
            (seg * 0.92).round(),
            (seg * 0.98).round(),
            (seg * 1.04).round(),
            (seg * 1.06).round(),
          ];
        }

        final products = [
          ProductSaleShare(
              name: 'Carrot Cake', unitsSold: math.max(1, 14 * days)),
          ProductSaleShare(
              name: 'Strawberry Cake', unitsSold: math.max(1, 10 * days)),
          ProductSaleShare(
              name: 'Strawberry Matcha', unitsSold: math.max(1, 9 * days)),
          ProductSaleShare(
              name: 'Choco Chip Cookies', unitsSold: math.max(1, 7 * days)),
        ];

        return SalesReport(
          period: ReportPeriod.custom,
          dateRange: dateRange,
          totalCentavos: totalCentavos,
          prevTotalCentavos: prevTotalCentavos,
          transactions: transactions,
          prevTransactions: prevTransactions,
          unsold: unsold,
          prevUnsold: prevUnsold,
          trendLabels: trendLabels,
          trendCentavos: trendCentavos,
          products: products,
        );
      }(),
  };
}
