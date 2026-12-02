import 'package:intl/intl.dart';

/// A product from the client catalog (`widget_client_lk/product_types`).
///
/// Only the fields needed by the catalog screen are kept: the vendor returns
/// the whole price card, but the client sees just the name and the sale price.
class Product {
  const Product({
    required this.id,
    required this.name,
    this.cost,
    this.discount,
    this.sectionName,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    final section = json['section'] is Map ? json['section'] as Map : const {};
    return Product(
      id: '${json['id'] ?? ''}',
      name: (json['name'] ?? '').toString().trim(),
      cost: _int(json['cost']),
      discount: _int(json['discount']),
      sectionName: (section['name'] ?? json['sectionName'])?.toString().trim(),
    );
  }

  final String id;
  final String name;

  /// Sale price in roubles; `null` when the vendor has no price.
  final int? cost;

  /// Percentage discount; parsed for completeness, not shown in the catalog.
  final int? discount;

  /// Catalog section name (`section.name`), used to pick the “points” category.
  final String? sectionName;

  /// Price for the row, e.g. `250 ★`; `—` when [cost] is unknown.
  String get priceLabel {
    final value = cost;
    if (value == null) return '—';
    return '${NumberFormat('#,##0', 'ru_RU').format(value)} ★';
  }

  static int? _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }
}

/// Flattens the vendor `items` payload into a plain product list.
///
/// `items` is an array of layout rows, each row an array of products
/// (`[[product, ...], [product]]`), so a naive `items.map(Product.fromJson)`
/// would lose the catalog. A flat map is also accepted as a fallback.
List<Product> parseProductRows(Object? raw) {
  if (raw is! List) return const <Product>[];
  final products = <Product>[];
  for (final row in raw) {
    if (row is List) {
      for (final item in row) {
        if (item is Map) {
          products.add(Product.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    } else if (row is Map) {
      products.add(Product.fromJson(Map<String, dynamic>.from(row)));
    }
  }
  return products;
}

/// Keeps products of [category] only; matching ignores case and outer spaces.
///
/// An empty category means the catalog is not configured, so nothing is shown.
List<Product> filterProductsByCategory(
  Iterable<Product> products,
  String category,
) {
  final needle = category.trim().toLowerCase();
  if (needle.isEmpty) return const <Product>[];
  return [
    for (final product in products)
      if ((product.sectionName ?? '').trim().toLowerCase() == needle) product,
  ];
}
