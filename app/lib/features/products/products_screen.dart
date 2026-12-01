import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/data_providers.dart';
import '../../core/models/product.dart';
import '../../core/network/api_failure.dart';
import '../../core/ui/theme.dart';

/// Catalog tab: products of the configured section, name and price only.
enum _ProductSort { name, priceAsc, priceDesc }

/// Catalog screen: products of the configured section, name and price only.
///
/// The whole screen is one [CustomScrollView] with no nested scrollables;
/// pull-to-refresh invalidates [productsProvider]. Sorting is local and does
/// not trigger a network request.
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  _ProductSort _sort = _ProductSort.name;

  Future<void> _refresh() async {
    ref.invalidate(productsProvider);
    try {
      await ref.read(productsProvider.future);
    } catch (_) {
      // The provider error is rendered by the error state below.
    }
  }

  void _selectName() {
    if (_sort == _ProductSort.name) return;
    setState(() => _sort = _ProductSort.name);
  }

  void _selectPrice() {
    setState(() {
      // First tap sorts ascending, the next one flips the direction.
      _sort = _sort == _ProductSort.priceAsc
          ? _ProductSort.priceDesc
          : _ProductSort.priceAsc;
    });
  }

  List<Product> _sorted(Iterable<Product> products) {
    final result = products.toList();
    result.sort((a, b) {
      switch (_sort) {
        case _ProductSort.name:
          return _compareNames(a, b);
        case _ProductSort.priceAsc:
        case _ProductSort.priceDesc:
          final left = a.cost;
          final right = b.cost;
          if (left == null && right == null) return _compareNames(a, b);
          // Products without a price always go last.
          if (left == null) return 1;
          if (right == null) return -1;
          final byPrice = left.compareTo(right);
          final priceOrder =
              _sort == _ProductSort.priceAsc ? byPrice : -byPrice;
          return priceOrder != 0 ? priceOrder : _compareNames(a, b);
      }
    });
    return result;
  }

  int _compareNames(Product a, Product b) {
    final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    if (byName != 0) return byName;
    return a.id.compareTo(b.id);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final catalog = ref.watch(productsProvider);
    final products = catalog.valueOrNull ?? const <Product>[];
    final visible = catalog.hasValue ? _sorted(products) : products;

    final loading = catalog.isLoading && !catalog.hasValue;
    final failed = catalog.hasError && !catalog.hasValue;
    final showList = catalog.hasValue && visible.isNotEmpty;

    final String subtitle;
    if (loading) {
      subtitle = 'Загружаем каталог…';
    } else if (failed) {
      subtitle = 'Каталог недоступен';
    } else {
      subtitle = formatProductsCount(visible.length);
    }

    final backAvailable = Navigator.of(context).canPop();

    return Scaffold(
      backgroundColor: palette.bg,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: palette.pinkDeep,
          backgroundColor: palette.surface,
          onRefresh: _refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (backAvailable)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: IconButton(
                            onPressed: () => Navigator.of(context).maybePop(),
                            tooltip: 'Назад',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            icon: Icon(
                              Icons.arrow_back_rounded,
                              color: palette.ink,
                            ),
                          ),
                        ),
                      Text(
                        'КАТАЛОГ',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: palette.pinkDeep,
                              letterSpacing: 1.6,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Товары',
                        style: Theme.of(context).textTheme.headlineLarge,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            Icons.storefront_outlined,
                            size: 15,
                            color: palette.muted,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              subtitle,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyLarge
                                  ?.copyWith(color: palette.muted),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (loading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (failed)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _ProductsStateView(
                    icon: Icons.cloud_off_outlined,
                    accent: palette.red,
                    title: 'Не удалось загрузить товары',
                    message: _errorText(catalog.error),
                    actionLabel: 'Повторить',
                    onAction: _refresh,
                  ),
                )
              else if (!showList)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _ProductsStateView(
                    icon: Icons.shopping_bag_outlined,
                    accent: palette.violet,
                    title: 'Товаров нет',
                    message: 'В этой категории пока нет товаров.',
                    actionLabel: 'Обновить',
                    onAction: _refresh,
                  ),
                )
              else ...[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        _SortChip(
                          label: 'Название',
                          selected: _sort == _ProductSort.name,
                          onTap: _selectName,
                        ),
                        const SizedBox(width: 8),
                        _SortChip(
                          label: 'Цена',
                          selected: _sort != _ProductSort.name,
                          icon: _sort == _ProductSort.priceAsc
                              ? Icons.arrow_upward_rounded
                              : _sort == _ProductSort.priceDesc
                                  ? Icons.arrow_downward_rounded
                                  : null,
                          onTap: _selectPrice,
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  sliver: SliverList.builder(
                    itemCount: visible.length,
                    itemBuilder: (context, index) => Padding(
                      padding: EdgeInsets.only(
                        bottom: index == visible.length - 1 ? 0 : 8,
                      ),
                      child: _ProductCard(product: visible[index]),
                    ),
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 28)),
            ],
          ),
        ),
      ),
    );
  }
}

/// «1 товар», «2 товара», «5 товаров».
String formatProductsCount(int count) {
  return '$count ${_plural(count, 'товар', 'товара', 'товаров')}';
}

String _plural(int count, String one, String few, String many) {
  final mod100 = count % 100;
  if (mod100 >= 11 && mod100 <= 14) return many;
  return switch (count % 10) {
    1 => one,
    2 || 3 || 4 => few,
    _ => many,
  };
}

String _errorText(Object? error) {
  if (error is UnauthorizedFailure) {
    return 'Сессия истекла. Войдите снова, чтобы увидеть каталог.';
  }
  if (error is NetworkFailure) {
    return 'Нет соединения. Проверьте сеть и попробуйте ещё раз.';
  }
  if (error is TimeoutFailure) {
    return 'Сервер долго не отвечает. Попробуйте ещё раз.';
  }
  if (error is VendorFailure) {
    return 'Сервис клуба временно недоступен. Попробуйте позже.';
  }
  if (error is ParseFailure) {
    return 'Не удалось разобрать ответ сервера. Попробуйте ещё раз.';
  }
  return 'Не удалось загрузить данные. Попробуйте ещё раз.';
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final hasPrice = product.cost != null;

    return Container(
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: palette.line),
        boxShadow: [
          BoxShadow(
            color: palette.ink.withValues(alpha: 0.045),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              product.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.titleMedium,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            product.priceLabel,
            style: text.titleMedium?.copyWith(
              color: hasPrice ? palette.ink : palette.muted,
              fontWeight: FontWeight.w800,
              fontSize: 15,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _SortChip extends StatelessWidget {
  const _SortChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Сортировать: $label',
      child: Material(
        color: selected ? palette.pinkSoft : palette.surface,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected ? palette.pink : palette.line,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: text.labelLarge?.copyWith(
                    color: selected ? palette.pinkDeep : palette.ink2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (icon != null) ...[
                  const SizedBox(width: 4),
                  Icon(icon, size: 15, color: palette.pinkDeep),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductsStateView extends StatelessWidget {
  const _ProductsStateView({
    required this.icon,
    required this.accent,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 28, color: accent),
          ),
          const SizedBox(height: 18),
          Text(title, textAlign: TextAlign.center, style: text.titleLarge),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: palette.muted),
          ),
          const SizedBox(height: 18),
          OutlinedButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}
