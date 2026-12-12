import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../cart/domain/cart.dart';
import '../domain/custom_order.dart';

/// Aggregated financial totals displayed in the Custom Orders summary header.
///
/// All currency fields are stored in integer centavos (for example, `₱1,000.00`
/// is `100000`) to avoid floating-point rounding errors.
class CustomOrderSalesSummary {
  /// Creates a summary snapshot of custom cake orders and payments.
  const CustomOrderSalesSummary({
    required this.totalOrdersCount,
    required this.totalContractValueCentavos,
    required this.collectedSalesCentavos,
    required this.pendingBalanceCentavos,
    required this.fullyPaidCount,
    required this.pickedUpCount,
    required this.receiptsIssuedCount,
  });

  /// Total number of custom orders recorded.
  final int totalOrdersCount;

  /// Combined full contract price of all custom orders in centavos.
  final int totalContractValueCentavos;

  /// Total deposits and settled balances already collected in centavos.
  final int collectedSalesCentavos;

  /// Remaining unpaid balance across all custom orders in centavos.
  final int pendingBalanceCentavos;

  /// Number of custom orders that are 100% paid.
  final int fullyPaidCount;

  /// Number of custom orders already handed over to customers.
  final int pickedUpCount;

  /// Number of custom orders that have an official sales receipt issued.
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

/// Manages the list of custom cake and pastry pre-orders.
///
/// Supports creating new pre-orders, updating order details, advancing kitchen
/// status (`inProgress` -> `ready` -> `pickedUp`), and recording final payments.
class CustomOrdersController extends StateNotifier<List<CustomOrder>> {
  /// Initializes the controller with starter sample custom orders.
  CustomOrdersController() : super(_initialCustomOrders);

  /// Inserts a new custom [order] at the top of the list so it appears first.
  void add(CustomOrder order) {
    state = [order, ...state];
  }

  /// Replaces the existing custom order matching [updated]'s ID.
  void update(CustomOrder updated) {
    state = [
      for (final o in state)
        if (o.id == updated.id) updated else o,
    ];
  }

  /// Updates the fulfillment [status] and optional payment/receipt fields for order [id].
  ///
  /// When [status] becomes [CustomOrderStatus.pickedUp] and [depositCentavos] is
  /// omitted, the collected amount automatically settles to the full order total.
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
            // Auto-settle remaining balance when marked as picked up.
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

  /// Deletes the custom order matching [id].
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
