enum ReportPeriod {
  daily('Daily', 'vs yesterday'),
  weekly('Weekly', 'vs last week'),
  monthly('Monthly', 'vs last month'),
  custom('Custom', 'vs prior period');

  const ReportPeriod(this.label, this.comparedTo);
  final String label;
  final String comparedTo;
}

class ProductSaleShare {
  const ProductSaleShare({
    required this.name,
    required this.unitsSold,
  });

  final String name;
  final int unitsSold;
}

class SalesReport {
  const SalesReport({
    required this.period,
    required this.dateRange,
    required this.totalCentavos,
    required this.prevTotalCentavos,
    required this.transactions,
    required this.prevTransactions,
    required this.unsold,
    required this.prevUnsold,
    required this.trendLabels,
    required this.trendCentavos,
    required this.products,
  });

  final ReportPeriod period;
  final String dateRange;
  final int totalCentavos;
  final int prevTotalCentavos;
  final int transactions;
  final int prevTransactions;
  final int unsold;
  final int prevUnsold;
  final List<String> trendLabels;
  final List<int> trendCentavos;
  final List<ProductSaleShare> products;

  int get averageCentavos =>
      transactions == 0 ? 0 : totalCentavos ~/ transactions;

  int get prevAverageCentavos =>
      prevTransactions == 0 ? 0 : prevTotalCentavos ~/ prevTransactions;

  ProductSaleShare? get topProduct {
    if (products.isEmpty) return null;
    return products.reduce((a, b) => a.unitsSold >= b.unitsSold ? a : b);
  }

  int sharePercent(ProductSaleShare item) {
    final totalUnits = products.fold(0, (s, p) => s + p.unitsSold);
    if (totalUnits == 0) return 0;
    return ((item.unitsSold * 100) / totalUnits).round();
  }
}
