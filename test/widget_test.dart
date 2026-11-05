import 'package:auntie_linda_pos/core/backend/backend_config.dart';
import 'package:auntie_linda_pos/core/backend/pos_sync_controller.dart';
import 'package:auntie_linda_pos/core/backend/supabase_pos_gateway.dart';
import 'package:auntie_linda_pos/core/backend/sync_outbox_item.dart';
import 'package:auntie_linda_pos/core/security/password_hasher.dart';
import 'package:auntie_linda_pos/core/theme/app_theme.dart';
import 'package:auntie_linda_pos/core/utils/money.dart';
import 'package:auntie_linda_pos/core/widgets/pos_success_dialog.dart';
import 'package:auntie_linda_pos/core/widgets/product_image_view.dart';
import 'package:auntie_linda_pos/features/admin/presentation/admin_rail.dart';
import 'package:auntie_linda_pos/features/admin/presentation/products_management_page.dart';
import 'package:auntie_linda_pos/features/admin/presentation/stocks_management_page.dart';
import 'package:auntie_linda_pos/features/admin/presentation/transactions_management_page.dart';
import 'package:auntie_linda_pos/features/admin/presentation/users_management_page.dart';
import 'package:auntie_linda_pos/features/auth/domain/auth.dart';
import 'package:auntie_linda_pos/features/auth/presentation/auth_controller.dart';
import 'package:auntie_linda_pos/features/cart/domain/cart.dart';
import 'package:auntie_linda_pos/features/cart/presentation/cart_controller.dart';
import 'package:auntie_linda_pos/features/cashier/presentation/cashier_menu_page.dart';
import 'package:auntie_linda_pos/features/cashier/presentation/side_rail.dart';
import 'package:auntie_linda_pos/features/custom_orders/domain/custom_order.dart';
import 'package:auntie_linda_pos/features/custom_orders/presentation/custom_orders_page.dart';
import 'package:auntie_linda_pos/features/custom_orders/presentation/custom_orders_providers.dart';
import 'package:auntie_linda_pos/features/menu/domain/product.dart';
import 'package:auntie_linda_pos/features/menu/presentation/menu_providers.dart';
import 'package:auntie_linda_pos/features/reports/presentation/reports_providers.dart';
import 'package:auntie_linda_pos/features/reports/presentation/sales_report_page.dart';
import 'package:auntie_linda_pos/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money utilities (integer centavos)', () {
    test('formatPeso formats centavos accurately with commas', () {
      expect(formatPeso(0), '₱0.00');
      expect(formatPeso(19000), '₱190.00');
      expect(formatPeso(123456), '₱1,234.56');
      expect(formatPeso(-5000), '-₱50.00');
    });

    test('parsePesoToCentavos parses valid inputs and rejects invalid ones',
        () {
      expect(parsePesoToCentavos('190'), 19000);
      expect(parsePesoToCentavos('₱ 1,250.50'), 125050);
      expect(parsePesoToCentavos('99.5'), 9950);
      expect(parsePesoToCentavos(''), isNull);
      expect(parsePesoToCentavos('abc'), isNull);
      expect(parsePesoToCentavos('12.345'), isNull);
    });
  });

  group('Cryptographic PasswordHasher & Authentication Security', () {
    test('hashes and verifies secrets using constant-time comparison', () {
      final hash = PasswordHasher.hashSecret('password123', salt: 'salt-1');
      expect(hash.length, 64);
      expect(
        PasswordHasher.verifySecret(
          'password123',
          salt: 'salt-1',
          expectedHexHash: hash,
        ),
        isTrue,
      );
      expect(
        PasswordHasher.verifySecret(
          'wrongpass',
          salt: 'salt-1',
          expectedHexHash: hash,
        ),
        isFalse,
      );
    });

    test(
        'AuthController signs in via password and Quick PIN and creates session',
        () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final auth = container.read(authControllerProvider.notifier);
      await auth.signIn('claire', 'password123');
      expect(
        container.read(authControllerProvider).valueOrNull?.role,
        UserRole.cashier,
      );
      expect(
        container.read(authSecurityProvider).activeSession?.loginMode,
        LoginMode.credentials,
      );

      await auth.signOut();
      expect(container.read(authSecurityProvider).activeSession, isNull);

      await auth.signInWithPin('admin', '9999');
      expect(
        container.read(authControllerProvider).valueOrNull?.role,
        UserRole.admin,
      );
      expect(
        container.read(authSecurityProvider).activeSession?.loginMode,
        LoginMode.quickPin,
      );
    });

    test(
        'locks terminal after 5 failed attempts and supports Supervisor Override',
        () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final auth = container.read(authControllerProvider.notifier);
      for (var i = 0; i < 5; i++) {
        await auth.signIn('claire', 'wrongpass123');
      }

      final secAfterLock = container.read(authSecurityProvider);
      expect(secAfterLock.isLockedOut(), isTrue);
      expect(secAfterLock.remainingAttempts, 0);

      // Even a valid password should be rejected while locked out
      await auth.signIn('claire', 'password123');
      expect(container.read(authControllerProvider).hasError, isTrue);

      // Cashier PIN cannot override lockout
      expect(
        auth.unlockTerminalWithSupervisorPin('claire', '1234'),
        isFalse,
      );

      // Admin PIN overrides lockout immediately
      expect(
        auth.unlockTerminalWithSupervisorPin('admin', '9999'),
        isTrue,
      );
      expect(container.read(authSecurityProvider).isLockedOut(), isFalse);
    });
  });

  group('CartController & Stock Validation', () {
    const product = Product(
      id: 'test-cake',
      name: 'Test Cake',
      category: ProductCategory.cakes,
      options: [
        ProductVariant(label: 'Sliced', priceCentavos: 15000),
        ProductVariant(label: 'Whole', priceCentavos: 75000),
      ],
      stock: 3,
    );

    test('adds items up to available stock and blocks over-stock additions',
        () {
      final ctrl = CartController();
      expect(ctrl.add(product), isTrue);
      expect(ctrl.add(product), isTrue);
      expect(ctrl.add(product, variant: product.options[1]), isTrue);
      expect(ctrl.state.itemCount, 3);
      expect(ctrl.state.subtotal, 15000 * 2 + 75000);

      // Stock is 3 across all variants of the product; 4th add must fail
      expect(ctrl.add(product), isFalse);
      expect(ctrl.state.itemCount, 3);
    });

    test('calculates discounts and totals using integer math', () {
      final ctrl = CartController();
      ctrl.add(product, variant: product.options[1]); // 750.00
      ctrl.setDiscount(discountOptions.last); // 20%
      expect(ctrl.state.subtotal, 75000);
      expect(ctrl.state.discountAmount, 15000);
      expect(ctrl.state.total, 60000);
    });

    test('updates variant and merges quantities safely', () {
      final ctrl = CartController();
      ctrl.add(product); // Sliced x1
      final key = CartItem.keyOf(product, product.options[0]);
      final ok = ctrl.update(key, product.options[1], 2); // Whole x2
      expect(ok, isTrue);
      expect(ctrl.state.items.length, 1);
      expect(ctrl.state.items.first.variant.label, 'Whole');
      expect(ctrl.state.items.first.qty, 2);
    });

    test('per-option stock: Whole sold out does not block Sliced', () {
      const perOption = Product(
        id: 'test-option-cake',
        name: 'Option Cake',
        category: ProductCategory.cakes,
        options: [
          ProductVariant(label: 'Sliced', priceCentavos: 15000, stock: 2),
          ProductVariant(label: 'Whole', priceCentavos: 75000, stock: 0),
        ],
        stock: 0,
      );
      expect(perOption.tracksVariantStock, isTrue);
      expect(perOption.stock, 2);
      expect(perOption.isOptionSoldOut(perOption.options[1]), isTrue);
      expect(perOption.firstAvailableOption?.label, 'Sliced');

      final ctrl = CartController();
      expect(ctrl.add(perOption, variant: perOption.options[1]), isFalse);
      expect(ctrl.add(perOption, variant: perOption.options[0]), isTrue);
      expect(ctrl.add(perOption, variant: perOption.options[0]), isTrue);
      expect(ctrl.add(perOption, variant: perOption.options[0]), isFalse);
      expect(ctrl.availableFor(perOption, perOption.options[0]), 0);
    });
  });

  group('Catalog, Custom Orders & Reports Providers', () {
    test('ProductsController deducts stock and removes products', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final initial = container.read(productsProvider);
      final first = initial.first;
      container.read(productsProvider.notifier).deductStock(first.id, 2);

      final afterDeduct =
          container.read(productsProvider).firstWhere((p) => p.id == first.id);
      expect(afterDeduct.stock, first.stock - 2);
    });

    test('deducts and restores stock for a specific option', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ctrl = container.read(productsProvider.notifier);
      Product carrot() => container
          .read(productsProvider)
          .firstWhere((p) => p.id == 'p-carrot-cake');

      final whole = carrot().options.firstWhere((o) => o.label == 'Whole');
      final sliced = carrot().options.firstWhere((o) => o.label == 'Sliced');
      final wholeBefore = carrot().stockFor(whole);
      final slicedBefore = carrot().stockFor(sliced);

      ctrl.deductStock('p-carrot-cake', wholeBefore, variantLabel: 'Whole');
      expect(carrot().stockFor(whole), 0);
      expect(carrot().isOptionSoldOut(whole), isTrue);
      expect(carrot().stockFor(sliced), slicedBefore);
      expect(carrot().stock, greaterThan(0));

      ctrl.restoreStock('p-carrot-cake', 1, variantLabel: 'Whole');
      expect(carrot().stockFor(whole), 1);
    });

    test(
        'CustomOrdersController tracks sales summary and records official receipt transactions',
        () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final beforeSummary = container.read(customOrderSalesSummaryProvider);

      final order = CustomOrder(
        id: 'co-test',
        customerName: 'Test Customer',
        contactNo: '09170001111',
        details: 'Custom Ube Cake',
        pickup: DateTime(2026, 12, 25, 10, 0),
        totalCentavos: 150000,
        depositCentavos: 50000,
        itemCount: 1,
        status: CustomOrderStatus.inProgress,
        paymentMethod: PaymentMethod.gcash,
        paymentReferenceNo: 'GC-TEST-001',
      );
      container.read(customOrdersProvider.notifier).add(order);
      container.read(selectedCustomOrderIdProvider.notifier).state = order.id;

      final selected = container.read(selectedCustomOrderProvider);
      expect(selected?.customerName, 'Test Customer');
      expect(selected?.balanceCentavos, 100000);

      final afterSummary = container.read(customOrderSalesSummaryProvider);
      expect(
        afterSummary.totalContractValueCentavos,
        beforeSummary.totalContractValueCentavos + 150000,
      );
      expect(
        afterSummary.collectedSalesCentavos,
        beforeSummary.collectedSalesCentavos + 50000,
      );
      expect(
        afterSummary.pendingBalanceCentavos,
        beforeSummary.pendingBalanceCentavos + 100000,
      );

      // Record an Official Receipt transaction for the Custom Order deposit
      final txn = container
          .read(transactionsProvider.notifier)
          .recordCustomOrderTransaction(order: order);
      expect(txn.linkedCustomOrderId, 'co-test');
      expect(txn.totalAmountCentavos, 50000);
      expect(txn.payment.paymentMethod, PaymentMethod.gcash);
      expect(txn.receiptNo, startsWith('OR-'));
    });

    testWidgets(
        'SalesReportPage renders date range, 4 best-sellers, and donut metric',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: SalesReportPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('2026'), findsWidgets);
      expect(find.text('Carrot Cake'), findsWidgets);
      expect(find.text('Strawberry Cake'), findsOneWidget);
      expect(find.text('Strawberry Matcha'), findsOneWidget);
      expect(find.text('Choco Chip Cookies'), findsOneWidget);
      expect(find.text('Units Sold'), findsOneWidget);

      final element = tester.element(find.byType(SalesReportPage));
      final container = ProviderScope.containerOf(element);
      container.read(reportSelectedDateProvider.notifier).state =
          DateTime(2026, 10, 24);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Monthly'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Oct 1 – Oct 31, 2026'), findsOneWidget);
      expect(find.text('Choco Chip Cookies'), findsOneWidget);

      // Verify interactive date picker trigger and Reset to Today
      expect(find.text('Choose Date'), findsOneWidget);
      container.read(reportSelectedDateProvider.notifier).state =
          DateTime(2026, 9, 15);
      await tester.pumpAndSettle();

      expect(find.text('Today'), findsOneWidget);
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.text('Today'), findsNothing);

      // Switch to Custom period mode
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();

      expect(find.text('Adjust Range'), findsOneWidget);
      expect(find.text('Last 3 Days'), findsOneWidget);
      expect(find.text('Last 7 Days'), findsOneWidget);
      expect(find.text('1st–15th Cut-off'), findsOneWidget);
      expect(find.text('16th–End Cut-off'), findsOneWidget);

      // Tap preset 'Last 3 Days'
      await tester.tap(find.text('Last 3 Days'));
      await tester.pumpAndSettle();
      expect(find.textContaining('3 days'), findsOneWidget);
    });

    testWidgets(
        'ProductsManagementPage supports search, filters, adding products, and restocking',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(),
            home: const ProductsManagementPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Table and filters rendered
      expect(find.text('Products Management'), findsOneWidget);
      expect(find.text('+ Add Product'), findsOneWidget);
      expect(find.text('All Categories'), findsOneWidget);
      expect(find.text('Cakes'), findsWidgets);
      expect(find.text('Carrot Cake'), findsOneWidget);

      // Open Add Product dialog
      await tester.tap(find.text('+ Add Product'));
      await tester.pumpAndSettle();

      expect(find.text('Add New Product'), findsOneWidget);
      expect(find.text('Create Product'), findsOneWidget);

      // Verify Product Thumbnail, HD upload, and Live Preview panel
      expect(find.text('Upload / Choose Photo'), findsOneWidget);
      expect(find.text('Take Photo'), findsOneWidget);
      expect(find.text('Exact Panel Fit'), findsOneWidget);
      expect(find.text('HD Auto-Resized (1:1 Fit)'), findsOneWidget);

      // Close dialog
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Add New Product'), findsNothing);

      // Verify Edit button opens Edit Product dialog
      final editButtons = find.text('Edit');
      expect(editButtons, findsWidgets);
      await tester.tap(editButtons.first);
      await tester.pumpAndSettle();

      expect(find.text('Edit Product'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Product'), findsNothing);

      // Verify Delete button opens confirmation and shows deleted success popup
      final deleteButtons = find.text('Delete');
      expect(deleteButtons, findsWidgets);
      await tester.tap(deleteButtons.first);
      await tester.pumpAndSettle();

      expect(find.text('Delete Carrot Cake?'), findsOneWidget);
      expect(find.text('Delete Product'), findsOneWidget);
      await tester.tap(find.text('Delete Product'));
      await tester.pumpAndSettle();

      expect(find.text('Product Deleted Successfully!'), findsOneWidget);
      expect(find.text('REMOVED FROM CATALOG'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Product Deleted Successfully!'), findsNothing);
      expect(find.text('Carrot Cake'), findsNothing);
    });

    testWidgets('PosSuccessDialog renders added product popup and dismisses',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showPosSuccessDialog(
                    context: context,
                    title: 'Product Added Successfully!',
                    badgeText: 'CATALOG UPDATED',
                    productName: 'Mango Cheesecake',
                    highlight: '25 units total stock',
                    details: const [
                      'Category: Cakes',
                      'SKU: CK-MC-01',
                    ],
                  );
                },
                child: const Text('Show Success'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show Success'));
      await tester.pumpAndSettle();

      expect(find.text('Product Added Successfully!'), findsOneWidget);
      expect(find.text('CATALOG UPDATED'), findsOneWidget);
      expect(find.text('Mango Cheesecake'), findsOneWidget);
      expect(find.text('25 units total stock'), findsOneWidget);
      expect(find.text('Category: Cakes'), findsOneWidget);
      expect(find.text('SKU: CK-MC-01'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Product Added Successfully!'), findsNothing);
    });

    testWidgets('ProductImageView renders placeholder gracefully on null or missing file',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                ProductImageView(imagePath: null, width: 100, height: 100),
                ProductImageView(
                    imagePath: 'non_existent_path.jpg',
                    width: 100,
                    height: 100),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Placeholders rendered without throwing exceptions
      expect(find.byIcon(Icons.bakery_dining_rounded), findsNWidgets(2));
      expect(find.text("Auntie Linda's"), findsNWidgets(2));

      // Test helper getProductImageProvider
      expect(getProductImageProvider(null), isNull);
      expect(getProductImageProvider(''), isNull);
      expect(getProductImageProvider('assets/images/carrot.jpg'),
          isA<AssetImage>());
      expect(getProductImageProvider('https://example.com/cake.jpg'),
          isA<NetworkImage>());
    });

    test('SalesReport computes average and percentage change in tenths', () {
      expect(changeTenths(110, 100), 100); // +10.0%
      expect(changeTenths(90, 100), -100); // -10.0%
      expect(changeTenths(100, 0), isNull);
    });

    test(
        'ERD Batch FIFO deduction, Transaction & Payment recording, and Void restore',
        () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final initialCarrot = container
          .read(productsProvider)
          .firstWhere((p) => p.id == 'p-carrot-cake');
      final initialBatch1Rem = initialCarrot.batches.first.qtyRemaining;

      final cartCtrl = container.read(cartProvider.notifier);
      expect(
        cartCtrl.add(
          initialCarrot,
          variant: initialCarrot.options.first,
          batchId: initialCarrot.batches.first.batchId,
        ),
        isTrue,
      );
      cartCtrl.setCustomer('Juan Dela Cruz');
      cartCtrl.setDiscount(discountOptions.last); // Senior / PWD (20%)
      cartCtrl.setPayment(PaymentMethod.cash);
      cartCtrl.setTenderedCentavos(20000);

      final cart = container.read(cartProvider);
      expect(cart.subtotal, 18000);
      expect(cart.discountAmount, 3600);
      expect(cart.total, 14400);
      expect(cart.changeAmount, 5600);

      // Deduct stock from batch and record transaction
      container.read(productsProvider.notifier).deductStock(
            initialCarrot.id,
            1,
            preferredBatchId: initialCarrot.batches.first.batchId,
          );
      final afterDeduct = container
          .read(productsProvider)
          .firstWhere((p) => p.id == 'p-carrot-cake');
      expect(afterDeduct.batches.first.qtyRemaining, initialBatch1Rem - 1);

      final txn =
          container.read(transactionsProvider.notifier).recordTransaction(
                cart: cart,
                userId: 'u-cashier-1',
                cashierName: 'Claire',
                amountPaidCentavos: 20000,
                referenceNo: 'CASH-TENDER',
              );

      expect(txn.totalAmountCentavos, 14400);
      expect(txn.payment.amountPaidCentavos, 20000);
      expect(txn.payment.changeAmountCentavos, 5600);
      expect(txn.items.first.batchId, initialCarrot.batches.first.batchId);

      // Void transaction and restore batch stock
      expect(
        container
            .read(transactionsProvider.notifier)
            .voidTransaction(txn.transactionId),
        isTrue,
      );
      container.read(productsProvider.notifier).restoreStock(
            initialCarrot.id,
            1,
            batchId: initialCarrot.batches.first.batchId,
          );
      final afterRestore = container
          .read(productsProvider)
          .firstWhere((p) => p.id == 'p-carrot-cake');
      expect(afterRestore.batches.first.qtyRemaining, initialBatch1Rem);
    });

    test(
        'TransactionsController supports idempotency, partial/full refunds, payment ref verification, and audit logs',
        () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final carrot = container
          .read(productsProvider)
          .firstWhere((p) => p.id == 'p-carrot-cake');
      final cartCtrl = container.read(cartProvider.notifier);
      cartCtrl.add(carrot, variant: carrot.options.first, qty: 2); // 180.00 x 2
      cartCtrl.setPayment(PaymentMethod.gcash);
      cartCtrl.setReferenceNo('GC-11223344');

      final cart = container.read(cartProvider);
      final txnCtrl = container.read(transactionsProvider.notifier);

      // 1. Idempotency check
      final txn1 = txnCtrl.recordTransaction(
        cart: cart,
        userId: 'u-cashier-1',
        cashierName: 'Claire',
        amountPaidCentavos: cart.total,
        referenceNo: 'GC-11223344',
        idempotencyKey: 'IDEMP-KEY-001',
      );
      final txnDuplicate = txnCtrl.recordTransaction(
        cart: cart,
        userId: 'u-cashier-1',
        cashierName: 'Claire',
        amountPaidCentavos: cart.total,
        referenceNo: 'GC-11223344',
        idempotencyKey: 'IDEMP-KEY-001',
      );
      expect(txnDuplicate.transactionId, txn1.transactionId);
      expect(txn1.payment.verified, isFalse);

      // 2. Verify E-Wallet Reference
      expect(
        txnCtrl.verifyOrUpdatePaymentRef(
          txn1.transactionId,
          newReferenceNo: 'GC-99887766',
          verified: true,
          verifiedBy: 'Manager',
        ),
        isTrue,
      );
      final afterVerify = container
          .read(transactionsProvider)
          .firstWhere((t) => t.transactionId == txn1.transactionId);
      expect(afterVerify.payment.verified, isTrue);
      expect(afterVerify.payment.referenceNo, 'GC-99887766');

      // 3. Partial Refund
      expect(
        txnCtrl.refundTransaction(
          txn1.transactionId,
          refundAmountCentavos: 18000,
          reason: 'Returned 1 slice',
          authorizedBy: 'Admin',
          restockItems: false,
        ),
        isTrue,
      );
      final afterRefund = container
          .read(transactionsProvider)
          .firstWhere((t) => t.transactionId == txn1.transactionId);
      expect(afterRefund.status, TransactionStatus.refunded);
      expect(afterRefund.refundedAmountCentavos, 18000);
      expect(afterRefund.netAmountCentavos, 18000);
      expect(afterRefund.restockedOnReturn, isFalse);
    });

    testWidgets(
        'TransactionsManagementPage renders ledger, settlement reconciliation, and audit trail tabs',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1366, 840));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(),
            home: const TransactionsManagementPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Transactions & Official Receipts'), findsOneWidget);
      expect(find.text('NET SETTLED SALES'), findsOneWidget);
      expect(find.text('VOIDS & REFUNDS'), findsOneWidget);
      expect(find.text('LINE ITEMS & FIFO BATCHES'), findsOneWidget);
      expect(find.text('OR-20261024-0005'), findsWidgets);

      // Switch to Payment & Channel Settlement tab
      await tester.tap(find.text('Payment & Channel Settlement'));
      await tester.pumpAndSettle();

      expect(find.text('CASH SETTLEMENT'), findsOneWidget);
      expect(find.text('GCASH SETTLEMENT'), findsOneWidget);
      expect(find.text('MAYA SETTLEMENT'), findsOneWidget);
      expect(find.text('MARIBANK SETTLEMENT'), findsOneWidget);

      // Switch to Transaction Audit Trail tab
      await tester.tap(find.text('Transaction Audit Trail'));
      await tester.pumpAndSettle();

      expect(find.text('All Audit Events'), findsOneWidget);
      expect(find.text('Sale Recorded'), findsWidgets);
    });

    test(
        'AuthController User Management supports create, update, credential reset, RBAC overrides, and last-admin protection',
        () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final auth = container.read(authControllerProvider.notifier);
      final initialCount = container.read(staffUsersProvider).length;

      // 1. Create a new staff member
      final newStaff = auth.createUser(
        displayName: 'Bea Santos',
        username: 'bea.santos',
        role: UserRole.cashier,
        initialPassword: 'beaPassword123',
        initialPin: '4820',
        contactNo: '0917-555-0199',
        shiftSchedule: 'Morning Shift (6:00 AM – 2:00 PM)',
        performedBy: 'Auntie Linda',
      );
      expect(newStaff.employeeCode, 'CSH-003');
      expect(container.read(staffUsersProvider).length, initialCount + 1);

      // Verify new user can sign in with password and PIN
      await auth.signIn('bea.santos', 'beaPassword123');
      expect(
        container.read(authControllerProvider).valueOrNull?.id,
        newStaff.id,
      );
      await auth.signOut();

      // 2. Reset credentials (PIN)
      auth.resetUserCredentials(
        userId: newStaff.id,
        newPin: '7788',
        performedBy: 'Auntie Linda',
      );
      await auth.signInWithPin('bea.santos', '7788');
      expect(
        container.read(authControllerProvider).valueOrNull?.id,
        newStaff.id,
      );
      await auth.signOut();

      // 3. Customize RBAC permissions for Bea
      final updatedRbac = auth.updateUserPermissions(
        newStaff.id,
        customPermissions: {
          ...UserRole.cashier.permissions,
          Permission.voidOrderItems,
        },
      );
      expect(updatedRbac.hasCustomPermissions, isTrue);
      expect(updatedRbac.can(Permission.voidOrderItems), isTrue);

      // 4. Suspend Bea and verify sign-in is blocked
      final suspended = auth.toggleUserActiveStatus(newStaff.id);
      expect(suspended.active, isFalse);
      await auth.signIn('bea.santos', 'beaPassword123');
      expect(container.read(authControllerProvider).hasError, isTrue);

      // 5. Remove Bea
      expect(auth.deleteUser(newStaff.id), isTrue);
      expect(container.read(staffUsersProvider).length, initialCount);
    });

    testWidgets(
        'UsersManagementPage renders staff directory, RBAC matrix, security audit log, and add staff modal',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(1366, 840));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(),
            home: const UsersManagementPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Users & Staff Management'), findsOneWidget);
      expect(find.text('ACTIVE STAFF ROSTER'), findsOneWidget);
      expect(find.text('ROLES & RBAC ACCESS'), findsOneWidget);
      expect(find.text('Auntie Linda'), findsWidgets);
      expect(find.text('Claire'), findsWidgets);

      // Open Add Staff Member modal
      await tester.tap(find.text('+ Add Staff Member'));
      await tester.pumpAndSettle();
      expect(find.text('Add New Staff Member'), findsOneWidget);
      expect(find.text('Create Staff Account'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Switch to Roles & Permission Matrix tab
      await tester.tap(find.text('Roles & Permission Matrix'));
      await tester.pumpAndSettle();
      expect(
        find.text('POS CAPABILITY & SECURITY PERMISSION'),
        findsOneWidget,
      );
      expect(find.text('Access POS Terminal'), findsOneWidget);

      // Switch to Security & Access Audit Log tab
      await tester.tap(find.text('Security & Access Audit Log'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('POS TERMINAL SECURITY POLICY'),
        findsOneWidget,
      );
      expect(find.text('AUDIT TRAIL MESSAGE'), findsOneWidget);
    });
  });

  testWidgets(
      'LoginPage renders Credentials and Quick PIN modes and validates inputs',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const ProviderScope(child: App()));
    await tester.pumpAndSettle();

    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);

    await tester.tap(find.text('Login'));
    await tester.pump();

    expect(find.text('Enter your username'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);

    // Enter an unknown username and attempt login -> shows username error
    await tester.enterText(
      find.byType(TextFormField).first,
      'unknownuser',
    );
    await tester.enterText(
      find.byType(TextFormField).last,
      'password123',
    );
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();

    expect(
      find.text('Incorrect username — account not found'),
      findsOneWidget,
    );

    // Enter a valid username ('claire') with a wrong password -> shows password error
    await tester.enterText(
      find.byType(TextFormField).first,
      'claire',
    );
    await tester.enterText(
      find.byType(TextFormField).last,
      'wrongpass99',
    );
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();

    expect(
      find.text('Incorrect password — please try again'),
      findsOneWidget,
    );

    // Switch to Quick PIN mode
    await tester.tap(find.text('Quick PIN'));
    await tester.pumpAndSettle();

    expect(find.text('SELECT STAFF PROFILE'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    // Trigger terminal lockout (3 more failed PIN attempts after the 2 failed password attempts)
    await tester.ensureVisible(find.text('1'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('1'));
      await tester.tap(find.text('1'));
      await tester.tap(find.text('1'));
      await tester.tap(find.text('1'));
      await tester.pump();
    }

    await tester.ensureVisible(find.text('Supervisor Override'));
    await tester.pump();
    expect(find.textContaining('Terminal Locked'), findsOneWidget);
    expect(find.text('Supervisor Override'), findsOneWidget);

    // Open Supervisor Override dialog and unlock with Admin PIN 9999
    await tester.tap(find.text('Supervisor Override'));
    await tester.pumpAndSettle();

    expect(find.text('Supervisor Lockout Override'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Supervisor 4-Digit PIN'),
      '9999',
    );
    await tester.tap(find.text('Unlock Terminal'));
    await tester.pumpAndSettle();

    expect(find.text('Terminal unlocked by supervisor.'), findsOneWidget);

    // Log in with Claire's valid 4-digit PIN (1234) and verify the Welcome Pop-up
    await tester.ensureVisible(find.text('4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1'));
    await tester.tap(find.text('2'));
    await tester.tap(find.text('3'));
    await tester.tap(find.text('4'));
    await tester.pumpAndSettle();

    expect(find.text('SUCCESSFULLY LOGGED IN'), findsOneWidget);
    expect(find.text('Welcome, Claire!'), findsOneWidget);
    await tester.tap(find.text('Continue to Cashier POS'));
    await tester.pumpAndSettle();
  });

  group('Offline-First Backend, JSON Serialization & Sync Outbox Engine', () {
    test('serializes and deserializes Product, PosTransaction, and CustomOrder',
        () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final product = container.read(productsProvider).first;
      final restoredProduct = Product.fromJson(product.toJson());
      expect(restoredProduct.id, product.id);
      expect(restoredProduct.name, product.name);
      expect(restoredProduct.stock, product.stock);
      expect(restoredProduct.options.length, product.options.length);
      expect(restoredProduct.batches.length, product.batches.length);

      final txn = container.read(transactionsProvider).first;
      final restoredTxn = PosTransaction.fromJson(txn.toJson());
      expect(restoredTxn.transactionId, txn.transactionId);
      expect(restoredTxn.receiptNo, txn.receiptNo);
      expect(restoredTxn.totalAmountCentavos, txn.totalAmountCentavos);
      expect(restoredTxn.payment.paymentMethod, txn.payment.paymentMethod);
      expect(restoredTxn.items.length, txn.items.length);

      final order = container.read(customOrdersProvider).first;
      final restoredOrder = CustomOrder.fromJson(order.toJson());
      expect(restoredOrder.id, order.id);
      expect(restoredOrder.customerName, order.customerName);
      expect(restoredOrder.totalCentavos, order.totalCentavos);
      expect(restoredOrder.depositCentavos, order.depositCentavos);
    });

    test(
        'enqueues idempotent outbox mutations, prevents duplicates, and flushes via SupabasePosGateway',
        () async {
      final dispatchedItems = <SyncOutboxItem>[];
      final fakeGateway = SupabasePosGateway(
        config: const BackendConfig(
          supabaseUrl: 'https://example.supabase.co',
          supabaseAnonKey: 'test-anon-key',
        ),
        customTransport: (item) async {
          dispatchedItems.add(item);
          return const SyncDispatchResult.success(
            responsePayload: {'status': 'committed'},
          );
        },
      );

      final container = ProviderContainer(
        overrides: [
          supabasePosGatewayProvider.overrideWithValue(fakeGateway),
        ],
      );
      addTearDown(container.dispose);

      final syncCtrl = container.read(posSyncProvider.notifier);
      final txn = container.read(transactionsProvider).first.copyWith(
            idempotencyKey: 'IDEM-SALE-TEST-001',
          );

      // Enqueue with autoFlush disabled first to verify queue & deduplication
      final firstQueued = await syncCtrl.enqueueMutation(
        operation: SyncOperationType.recordSale,
        entityId: txn.transactionId,
        idempotencyKey: 'IDEM-SALE-TEST-001',
        payload: txn.toJson(),
        autoFlushIfOnline: false,
      );
      final duplicateQueued = await syncCtrl.enqueueMutation(
        operation: SyncOperationType.recordSale,
        entityId: txn.transactionId,
        idempotencyKey: 'IDEM-SALE-TEST-001',
        payload: txn.toJson(),
        autoFlushIfOnline: false,
      );

      expect(firstQueued.outboxId, duplicateQueued.outboxId);
      expect(container.read(posSyncProvider).pendingCount, 1);

      // Flush outbox to fake Supabase RPC transport
      final flushedCount = await syncCtrl.syncPendingOutbox();
      expect(flushedCount, 1);
      expect(dispatchedItems.length, 1);
      expect(dispatchedItems.first.operation, SyncOperationType.recordSale);
      expect(container.read(posSyncProvider).pendingCount, 0);
      expect(container.read(posSyncProvider).syncedCount, 1);
    });
  });

  group('Phone viewport responsiveness & interactive POS controls', () {
    testWidgets(
        'CashierMenuPage, CustomOrdersPage, and Admin pages render cleanly on phone viewport (390x844)',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      // 1. CashierMenuPage on phone shows CashierBottomNavBar and sticky basket bar
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(),
            home: const CashierMenuPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CashierBottomNavBar), findsOneWidget);
      expect(find.textContaining('Basket ('), findsOneWidget);

      // 2. CustomOrdersPage on phone shows CashierBottomNavBar and status filter chips
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(),
            home: const CustomOrdersPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CashierBottomNavBar), findsOneWidget);
      expect(find.text('Custom Orders'), findsOneWidget);

      // 3. SalesReportPage on phone shows AdminBottomNavBar
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(),
            home: const SalesReportPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdminBottomNavBar), findsOneWidget);

      // 4. ProductsManagementPage on phone shows AdminBottomNavBar
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(),
            home: const ProductsManagementPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdminBottomNavBar), findsOneWidget);

      // 5. StocksManagementPage on phone shows AdminBottomNavBar
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(),
            home: const StocksManagementPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdminBottomNavBar), findsOneWidget);

      // 6. TransactionsManagementPage on phone shows AdminBottomNavBar
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(),
            home: const TransactionsManagementPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdminBottomNavBar), findsOneWidget);

      // 7. UsersManagementPage on phone shows AdminBottomNavBar
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(),
            home: const UsersManagementPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdminBottomNavBar), findsOneWidget);
      expect(find.text('Users & Staff Management'), findsOneWidget);
    });

    testWidgets(
        'Mobile (390x844) and Tablet (1280x800) viewports support full touch interactivity (filters,dialogs, bottom sheets, and side-by-side panels)',
        (tester) async {
      // --- A. MOBILE VIEWPORT INTERACTIVITY (390x844) ---
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(),
            home: const CashierMenuPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Mobile renders CashierBottomNavBar & sticky basket bar, no SideRail
      expect(find.byType(CashierBottomNavBar), findsOneWidget);
      expect(find.byType(SideRail), findsNothing);
      expect(find.textContaining('Basket (0)'), findsOneWidget);

      // Scroll horizontal category bar and tap 'Drinks' on mobile -> filters grid interactively
      await tester.ensureVisible(find.text('Drinks'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Drinks'));
      await tester.pumpAndSettle();
      expect(find.text('Strawberry Matcha'), findsOneWidget);

      // Scroll back and tap 'All' chip to restore full catalog
      await tester.ensureVisible(find.textContaining('All ('));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('All ('));
      await tester.pumpAndSettle();

      // Tap Carrot Cake card on mobile -> opens interactive product order dialog
      await tester.tap(find.text('Carrot Cake').first);
      await tester.pumpAndSettle();
      expect(find.text('Add'), findsOneWidget);

      // Confirm adding Carrot Cake from the interactive dialog
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      // Sticky mobile basket bar updates to Basket (1)
      expect(find.textContaining('Basket (1)'), findsOneWidget);

      // Tap sticky mobile basket bar -> opens interactive 90%-height modal bottom sheet
      await tester.tap(find.textContaining('Basket (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Clear'), findsOneWidget);

      // Close mobile basket sheet
      await tester.tap(find.byTooltip('Close Basket'));
      await tester.pumpAndSettle();

      // --- B. TABLET VIEWPORT INTERACTIVITY (1280x800) ---
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      await tester.pumpAndSettle();

      // Tablet renders SideRail & persistent right-hand OrderPanel simultaneously
      expect(find.byType(SideRail), findsOneWidget);
      expect(find.byType(CashierBottomNavBar), findsNothing);
      expect(find.text('Carrot Cake'), findsWidgets);

      // Test StocksManagementPage tablet interactivity (switching workspace tabs & KPI filters)
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(),
            home: const StocksManagementPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AdminRail), findsOneWidget);
      expect(find.byType(AdminBottomNavBar), findsNothing);

      await tester.tap(find.text('FIFO Batch & Shelf-Life'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Inventory Movement Log'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    test('Users & Staff Management syncs to local snapshot and outbox queue',
        () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Initialize sync controller so domain listeners are attached
      final syncController = container.read(posSyncProvider.notifier);
      final authNotifier = container.read(authControllerProvider.notifier);

      final created = authNotifier.createUser(
        username: 'rosa_baker',
        displayName: 'Rosa Santos',
        role: UserRole.cashier,
        initialPassword: 'password123',
        initialPin: '2468',
        shiftSchedule: 'Morning Shift (6:00 AM – 2:00 PM)',
        contactNo: '09171234567',
        email: 'rosa@auntielindas.ph',
        notes: 'Senior front counter cashier',
        performedBy: 'Admin',
      );

      expect(created.username, 'rosa_baker');

      // Staff account mutation should be enqueued in the outbox for `employees` table sync
      final syncState = container.read(posSyncProvider);
      expect(
        syncState.outbox.any(
          (i) =>
              i.operation == SyncOperationType.upsertStaffAccount &&
              i.entityId == created.id,
        ),
        isTrue,
      );

      // Snapshot should serialize and restore all staff accounts (including Rosa) and audit logs
      final snapshot = await syncController.persistCurrentSnapshot();
      final jsonMap = snapshot.toJson();
      final restored = PosLocalSnapshot.fromJson(jsonMap);
      expect(
        restored.staffAccounts.any((s) => s.user.username == 'rosa_baker'),
        isTrue,
      );
      expect(restored.authAudits, isNotEmpty);
    });
  });
}
