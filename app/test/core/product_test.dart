import 'package:dance/core/models/product.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Product.fromJson', () {
    test('reads the catalog fields and the section name', () {
      final product = Product.fromJson({
        'id': 7,
        'name': ' Тест: Минимум ',
        'cost': 250,
        'discount': 10,
        'purchaseCost': 150,
        'section': {
          'id': 5,
          'entity': 'productSection',
          'name': 'Товары за баллы',
        },
      });

      expect(product.id, '7');
      expect(product.name, 'Тест: Минимум');
      expect(product.cost, 250);
      expect(product.discount, 10);
      expect(product.sectionName, 'Товары за баллы');
    });

    test('keeps a missing price null', () {
      final product = Product.fromJson({'id': 8, 'name': 'Без цены'});

      expect(product.cost, isNull);
      expect(product.sectionName, isNull);
    });
  });

  group('parseProductRows', () {
    test('flattens nested layout rows into a flat list', () {
      final products = parseProductRows([
        [
          {
            'id': 7,
            'name': 'Тест: Минимум',
            'cost': 250,
            'section': {'id': 5, 'name': 'Товары за баллы'},
          },
          {
            'id': 8,
            'name': 'Тест: Максимум',
            'cost': 300,
            'section': {'id': 5, 'name': 'Товары за баллы'},
          },
        ],
        [
          {
            'id': 9,
            'name': 'Другой раздел',
            'cost': null,
            'section': {'id': 6, 'name': 'Абонементы'},
          },
        ],
      ]);

      expect(products.map((product) => product.id), ['7', '8', '9']);
      expect(products.map((product) => product.name), [
        'Тест: Минимум',
        'Тест: Максимум',
        'Другой раздел',
      ]);
      expect(products.last.sectionName, 'Абонементы');
    });

    test('accepts a flat list and rejects a malformed payload', () {
      expect(
        parseProductRows([
          {'id': 1, 'name': 'Плоский', 'cost': 100},
        ]).single.name,
        'Плоский',
      );
      expect(parseProductRows(null), isEmpty);
      expect(parseProductRows('not a list'), isEmpty);
      expect(parseProductRows([null, 42]), isEmpty);
    });
  });

  group('filterProductsByCategory', () {
    const products = [
      Product(id: '1', name: 'Первый', sectionName: 'Товары за баллы'),
      Product(id: '2', name: 'Второй', sectionName: ' ТОВАРЫ ЗА БАЛЛЫ '),
      Product(id: '3', name: 'Третий', sectionName: 'Абонементы'),
      Product(id: '4', name: 'Без раздела'),
    ];

    test('matches the section ignoring case and outer spaces', () {
      final filtered = filterProductsByCategory(
        products,
        '  товары за баллы  ',
      );

      expect(filtered.map((product) => product.id), ['1', '2']);
    });

    test('returns nothing for an empty category', () {
      expect(filterProductsByCategory(products, ''), isEmpty);
      expect(filterProductsByCategory(products, '   '), isEmpty);
    });

    test('does not match a different section', () {
      expect(filterProductsByCategory(products, 'Абонементы').single.id, '3');
    });
  });

  group('Product.priceLabel', () {
    test('formats roubles and pads thousands', () {
      expect(
        const Product(id: '1', name: 'Товар', cost: 250).priceLabel,
        '250 ₽',
      );
      expect(
        const Product(id: '2', name: 'Товар', cost: 10350).priceLabel,
        '10\u00A0350 ₽',
      );
    });

    test('shows a dash without a price', () {
      expect(const Product(id: '3', name: 'Товар').priceLabel, '—');
    });
  });
}
