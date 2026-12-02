import 'dart:async';

import 'package:dance/core/data/data_providers.dart';
import 'package:dance/core/models/product.dart';
import 'package:dance/core/network/api_failure.dart';
import 'package:dance/core/ui/theme.dart';
import 'package:dance/features/products/products_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pumpProducts(
    WidgetTester tester,
    FutureOr<List<Product>> Function(Ref ref) load,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productsProvider.overrideWith(load),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const ProductsScreen(),
        ),
      ),
    );
  }

  void expectTopToBottom(WidgetTester tester, List<String> labels) {
    final positions = [
      for (final label in labels) tester.getTopLeft(find.text(label)).dy,
    ];
    for (var index = 1; index < positions.length; index++) {
      expect(
        positions[index],
        greaterThan(positions[index - 1]),
        reason: '«${labels[index]}» should be below «${labels[index - 1]}»',
      );
    }
  }

  final catalog = [
    const Product(id: '1', name: 'Яблоко', cost: 300),
    const Product(id: '2', name: 'Апельсин', cost: 100),
    const Product(id: '3', name: 'Банан'),
    const Product(id: '4', name: 'Груша', cost: 100),
  ];

  testWidgets('renders product names and prices sorted by name', (
    tester,
  ) async {
    await pumpProducts(tester, (ref) async => const [
          Product(id: '1', name: 'Яблоко', cost: 300),
          Product(id: '2', name: 'Апельсин', cost: 250),
        ]);
    await tester.pumpAndSettle();

    expect(find.text('Товары'), findsOneWidget);
    expect(find.text('2 товара'), findsOneWidget);
    expect(find.text('Апельсин'), findsOneWidget);
    expect(find.text('250 ★'), findsOneWidget);
    expect(find.text('Яблоко'), findsOneWidget);
    expect(find.text('300 ★'), findsOneWidget);
    expectTopToBottom(tester, ['Апельсин', 'Яблоко']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sorts by price ascending and back descending, null last', (
    tester,
  ) async {
    await pumpProducts(tester, (ref) async => catalog);
    await tester.pumpAndSettle();

    // Default A–Z.
    expectTopToBottom(tester, ['Апельсин', 'Банан', 'Груша', 'Яблоко']);

    await tester.tap(find.text('Цена'));
    await tester.pumpAndSettle();
    expectTopToBottom(tester, ['Апельсин', 'Груша', 'Яблоко', 'Банан']);
    expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);

    await tester.tap(find.text('Цена'));
    await tester.pumpAndSettle();
    expectTopToBottom(tester, ['Яблоко', 'Апельсин', 'Груша', 'Банан']);
    expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);

    await tester.tap(find.text('Название'));
    await tester.pumpAndSettle();
    expectTopToBottom(tester, ['Апельсин', 'Банан', 'Груша', 'Яблоко']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the empty state when the category has no products', (
    tester,
  ) async {
    await pumpProducts(tester, (ref) async => const <Product>[]);
    await tester.pumpAndSettle();

    expect(find.text('0 товаров'), findsOneWidget);
    expect(find.text('Товаров нет'), findsOneWidget);
    expect(find.text('В этой категории пока нет товаров.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the error state with retry', (tester) async {
    await pumpProducts(
      tester,
      (ref) async => throw const VendorFailure('Каталог недоступен'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Не удалось загрузить товары'), findsOneWidget);
    expect(find.text('Повторить'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a loader while the catalog is loading', (tester) async {
    final pending = Completer<List<Product>>();
    await pumpProducts(tester, (ref) => pending.future);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Загружаем каталог…'), findsOneWidget);

    pending.complete(const <Product>[]);
    await tester.pumpAndSettle();
    expect(find.text('Товаров нет'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pull-to-refresh reloads the catalog', (tester) async {
    var loads = 0;
    await pumpProducts(tester, (ref) async {
      loads += 1;
      if (loads == 1) {
        return const [Product(id: '1', name: 'Старый товар', cost: 100)];
      }
      return const [Product(id: '2', name: 'Новый товар', cost: 200)];
    });
    await tester.pumpAndSettle();

    expect(find.text('Старый товар'), findsOneWidget);
    expect(find.text('Новый товар'), findsNothing);

    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, 320),
      1000,
    );
    await tester.pumpAndSettle();

    expect(loads, greaterThanOrEqualTo(2));
    expect(find.text('Новый товар'), findsOneWidget);
    expect(find.text('Старый товар'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
