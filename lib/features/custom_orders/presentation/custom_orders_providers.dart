import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/custom_order.dart';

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
  }) {
    state = [
      for (final o in state)
        if (o.id == id)
          o.copyWith(status: status, transactionId: transactionId)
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
