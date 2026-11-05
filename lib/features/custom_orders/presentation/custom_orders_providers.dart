import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../cart/domain/cart.dart';
import '../domain/custom_order.dart';

class CustomOrderSalesSummary {
  const CustomOrderSalesSummary({
    required this.totalOrdersCount,
    required this.totalContractValueCentavos,
    required this.collectedSalesCentavos,
    required this.pendingBalanceCentavos,
    required this.fullyPaidCount,
    required this.pickedUpCount,
    required this.receiptsIssuedCount,
  });

  final int totalOrdersCount;
  final int totalContractValueCentavos;
  final int collectedSalesCentavos;
  final int pendingBalanceCentavos;
  final int fullyPaidCount;
  final int pickedUpCount;
  final int receiptsIssuedCount;
}

final _initialCustomOrders = <CustomOrder>[
  CustomOrder(
    id: 'co-1',
    customerName: 'Maria Santos',
    contactNo: '09171234567',
    details:
        '2-Tier Carrot Cake with cream cheese frosting, "Happy 60th Birthday Lola!" dedication',
    pickup: DateTime(2026, 10, 22, 14, 0),
    totalCentavos: 240000,
    depositCentavos: 120000,
    itemCount: 1,
    status: CustomOrderStatus.inProgress,
    userId: 'u-cashier-1',
    cashierName: 'Claire',
    cashierCode: 'CSH-001',
    paymentMethod: PaymentMethod.gcash,
    paymentReferenceNo: 'GC-55182930',
  ),
  CustomOrder(
    id: 'co-2',
    customerName: 'Carlo Reyes',
    contactNo: '09189876543',
    details: 'Whole Strawberry Shortcake + 2 Boxes of Choco Chip Cookies',
    pickup: DateTime(2026, 10, 21, 10, 30),
    totalCentavos: 162000,
    depositCentavos: 100000,
    itemCount: 3,
    status: CustomOrderStatus.ready,
    userId: 'u-cashier-2',
    cashierName: 'Marco',
    cashierCode: 'CSH-002',
    paymentMethod: PaymentMethod.cash,
    paymentReferenceNo: 'CASH-TENDER',
  ),
  CustomOrder(
    id: 'co-3',
    customerName: 'Angela Dela Cruz',
    contactNo: '09205554321',
    details: 'Custom Bento Cake (Matcha & Chocolate) with gold leaf',
    pickup: DateTime(2026, 10, 19, 16, 0),
    totalCentavos: 95000,
    depositCentavos: 95000,
    itemCount: 2,
    status: CustomOrderStatus.pickedUp,
    userId: 'u-cashier-1',
    cashierName: 'Claire',
    cashierCode: 'CSH-001',
    receiptNo: 'OR-20261019-CO03',
    paymentMethod: PaymentMethod.maya,
    paymentReferenceNo: 'MY-66291044',
  ),
];

class CustomOrdersController extends StateNotifier<List<CustomOrder>> {
  CustomOrdersController() : super(_initialCustomOrders);

  void add(CustomOrder order) {
    state = [order, ...state];
  }

  void update(CustomOrder updated) {
    state = [
      for (final o in state)
        if (o.id == updated.id) updated else o,
    ];
  }

  void setStatus(
    String id,
    CustomOrderStatus status, {
    String? transactionId,
    String? receiptNo,
    int? depositCentavos,
    PaymentMethod? paymentMethod,
    String? paymentReferenceNo,
  }) {
    state = [
      for (final o in state)
        if (o.id == id)
          o.copyWith(
            status: status,
            transactionId: transactionId ?? o.transactionId,
            receiptNo: receiptNo ?? o.receiptNo,
            depositCentavos: depositCentavos ??
                (status == CustomOrderStatus.pickedUp
                    ? o.totalCentavos
                    : o.depositCentavos),
            paymentMethod: paymentMethod ?? o.paymentMethod,
            paymentReferenceNo: paymentReferenceNo ?? o.paymentReferenceNo,
          )
        else
          o,
    ];
  }

  void remove(String id) {
    state = state.where((o) => o.id != id).toList();
  }

  /// Hydrates custom orders from local/remote storage.
  void hydrate(List<CustomOrder> orders) {
    if (orders.isEmpty) return;
    state = List<CustomOrder>.unmodifiable(orders);
  }
}

final customOrdersProvider =
    StateNotifierProvider<CustomOrdersController, List<CustomOrder>>(
  (_) => CustomOrdersController(),
);

final customOrderSalesSummaryProvider = Provider<CustomOrderSalesSummary>((ref) {
  final orders = ref.watch(customOrdersProvider);
  var totalValue = 0;
  var collected = 0;
  var pending = 0;
  var fullyPaid = 0;
  var pickedUp = 0;
  var receipts = 0;

  for (final o in orders) {
    totalValue += o.totalCentavos;
    final paidAmount = o.status == CustomOrderStatus.pickedUp
        ? o.totalCentavos
        : o.depositCentavos.clamp(0, o.totalCentavos);
    collected += paidAmount;
    pending += (o.totalCentavos - paidAmount).clamp(0, o.totalCentavos);
    if (o.isFullyPaid || o.status == CustomOrderStatus.pickedUp) {
      fullyPaid++;
    }
    if (o.status == CustomOrderStatus.pickedUp) {
      pickedUp++;
    }
    if ((o.receiptNo != null && o.receiptNo!.isNotEmpty) ||
        (o.transactionId != null && o.transactionId!.isNotEmpty) ||
        o.depositCentavos > 0 ||
        o.status == CustomOrderStatus.pickedUp) {
      receipts++;
    }
  }

  return CustomOrderSalesSummary(
    totalOrdersCount: orders.length,
    totalContractValueCentavos: totalValue,
    collectedSalesCentavos: collected,
    pendingBalanceCentavos: pending,
    fullyPaidCount: fullyPaid,
    pickedUpCount: pickedUp,
    receiptsIssuedCount: receipts,
  );
});

final customOrderSearchProvider = StateProvider<String>((_) => '');

final selectedCustomOrderIdProvider = StateProvider<String?>((_) => null);

final filteredCustomOrdersProvider = Provider<List<CustomOrder>>((ref) {
  final orders = ref.watch(customOrdersProvider);
  final query = ref.watch(customOrderSearchProvider).trim().toLowerCase();
  if (query.isEmpty) return orders;
  return orders
      .where(
        (o) =>
            o.customerName.toLowerCase().contains(query) ||
            o.details.toLowerCase().contains(query) ||
            o.contactNo.toLowerCase().contains(query) ||
            o.cashierName.toLowerCase().contains(query) ||
            o.cashierCode.toLowerCase().contains(query),
      )
      .toList();
});

final selectedCustomOrderProvider = Provider<CustomOrder?>((ref) {
  final id = ref.watch(selectedCustomOrderIdProvider);
  if (id == null) return null;
  final orders = ref.watch(customOrdersProvider);
  for (final o in orders) {
    if (o.id == id) return o;
  }
  return null;
});
