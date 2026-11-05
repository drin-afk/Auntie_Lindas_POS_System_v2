import '../../cart/domain/cart.dart';

enum CustomOrderStatus {
  inProgress,
  ready,
  pickedUp,
}

class CustomOrder {
  const CustomOrder({
    required this.id,
    required this.customerName,
    required this.contactNo,
    required this.details,
    required this.pickup,
    required this.totalCentavos,
    required this.depositCentavos,
    required this.itemCount,
    required this.status,
    this.userId = 'u-cashier-1',
    this.cashierName = 'Claire',
    this.cashierCode = 'CSH-001',
    this.transactionId,
    this.receiptNo,
    this.paymentMethod = PaymentMethod.cash,
    this.paymentReferenceNo = '',
    this.createdAt,
  });

  final String id;
  final String customerName;
  final String contactNo;
  final String details;
  final DateTime pickup;
  final int totalCentavos;
  final int depositCentavos;
  final int itemCount;
  final CustomOrderStatus status;
  final String userId;
  final String cashierName;
  final String cashierCode;
  final String? transactionId;
  final String? receiptNo;
  final PaymentMethod paymentMethod;
  final String paymentReferenceNo;
  final DateTime? createdAt;

  int get balanceCentavos =>
      (totalCentavos - depositCentavos).clamp(0, totalCentavos);

  bool get isFullyPaid => totalCentavos > 0 && balanceCentavos == 0;

  CustomOrder copyWith({
    String? id,
    String? customerName,
    String? contactNo,
    String? details,
    DateTime? pickup,
    int? totalCentavos,
    int? depositCentavos,
    int? itemCount,
    CustomOrderStatus? status,
    String? userId,
    String? cashierName,
    String? cashierCode,
    String? transactionId,
    String? receiptNo,
    PaymentMethod? paymentMethod,
    String? paymentReferenceNo,
    DateTime? createdAt,
  }) {
    return CustomOrder(
      id: id ?? this.id,
      customerName: customerName ?? this.customerName,
      contactNo: contactNo ?? this.contactNo,
      details: details ?? this.details,
      pickup: pickup ?? this.pickup,
      totalCentavos: totalCentavos ?? this.totalCentavos,
      depositCentavos: depositCentavos ?? this.depositCentavos,
      itemCount: itemCount ?? this.itemCount,
      status: status ?? this.status,
      userId: userId ?? this.userId,
      cashierName: cashierName ?? this.cashierName,
      cashierCode: cashierCode ?? this.cashierCode,
      transactionId: transactionId ?? this.transactionId,
      receiptNo: receiptNo ?? this.receiptNo,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentReferenceNo: paymentReferenceNo ?? this.paymentReferenceNo,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'customerName': customerName,
        'contactNo': contactNo,
        'details': details,
        'pickup': pickup.toIso8601String(),
        'totalCentavos': totalCentavos,
        'depositCentavos': depositCentavos,
        'itemCount': itemCount,
        'status': status.name,
        'userId': userId,
        'cashierName': cashierName,
        'cashierCode': cashierCode,
        'transactionId': transactionId,
        'receiptNo': receiptNo,
        'paymentMethod': paymentMethod.label,
        'paymentReferenceNo': paymentReferenceNo,
        'createdAt': createdAt?.toIso8601String(),
      };

  factory CustomOrder.fromJson(Map<String, dynamic> json) {
    final statusStr = json['status'] as String? ?? 'inProgress';
    final status = CustomOrderStatus.values.firstWhere(
      (s) => s.name == statusStr,
      orElse: () => CustomOrderStatus.inProgress,
    );
    final methodStr = json['paymentMethod'] as String? ?? 'CASH';
    final method = PaymentMethod.values.firstWhere(
      (m) => m.label == methodStr || m.name == methodStr,
      orElse: () => PaymentMethod.cash,
    );
    return CustomOrder(
      id: json['id'] as String? ?? '',
      customerName: json['customerName'] as String? ?? '',
      contactNo: json['contactNo'] as String? ?? '',
      details: json['details'] as String? ?? '',
      pickup:
          DateTime.tryParse(json['pickup'] as String? ?? '') ?? DateTime.now(),
      totalCentavos: (json['totalCentavos'] as num?)?.toInt() ?? 0,
      depositCentavos: (json['depositCentavos'] as num?)?.toInt() ?? 0,
      itemCount: (json['itemCount'] as num?)?.toInt() ?? 1,
      status: status,
      userId: json['userId'] as String? ?? 'u-cashier-1',
      cashierName: json['cashierName'] as String? ?? 'Claire',
      cashierCode: json['cashierCode'] as String? ?? 'CSH-001',
      transactionId: json['transactionId'] as String?,
      receiptNo: json['receiptNo'] as String?,
      paymentMethod: method,
      paymentReferenceNo: json['paymentReferenceNo'] as String? ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String)
          : null,
    );
  }
}
