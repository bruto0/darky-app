import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../models/account.dart';
import '../models/bonus.dart';
import '../models/booking.dart';
import '../models/deposit.dart';
import '../models/paged.dart';
import '../models/product.dart';
import '../models/schedule_item.dart';
import '../models/visit.dart';
import '../network/api_failure.dart';
import '../settings/app_settings.dart';
import '../storage/session.dart';
import 'widget_lk_repository.dart';

final widgetLkRepositoryProvider = Provider<WidgetLkRepository>((ref) {
  return WidgetLkRepository(
    api: ref.watch(apiClientProvider),
    config: ref.watch(appConfigProvider),
    clock: ref.watch(branchClockProvider),
  );
});

Session _session(Ref ref) {
  final session = ref.watch(sessionControllerProvider).valueOrNull;
  if (session == null) {
    throw const UnauthorizedFailure();
  }
  return session;
}

final accountsProvider = FutureProvider.autoDispose<List<Account>>((ref) async {
  return ref.watch(widgetLkRepositoryProvider).accounts(_session(ref));
});

final scheduleDayProvider =
    FutureProvider.autoDispose.family<List<ScheduleItem>, DateTime>(
  (ref, day) {
    return ref.watch(widgetLkRepositoryProvider).schedule(_session(ref), day);
  },
);

final visitsPageProvider =
    FutureProvider.autoDispose.family<Paged<Visit>, int>((ref, page) {
  return ref.watch(widgetLkRepositoryProvider).visits(_session(ref), page);
});

final depositsPageProvider =
    FutureProvider.autoDispose.family<Paged<Deposit>, int>((ref, page) {
  return ref.watch(widgetLkRepositoryProvider).deposits(_session(ref), page);
});

final bonusesPageProvider =
    FutureProvider.autoDispose.family<Paged<Bonus>, int>((ref, page) {
  return ref.watch(widgetLkRepositoryProvider).bonuses(_session(ref), page);
});

/// Current bonus balance, derived from the newest history operation.
///
/// The profile saved at login contains a bonus snapshot and is never refreshed;
/// after accruals/spendings it becomes stale. The latest `bonuses` row carries
/// the running `clientBonus` balance, which is what the home header and the
/// "Баллы" total card should show.
final bonusBalanceProvider = FutureProvider.autoDispose<int>((ref) async {
  final fallback =
      ref.watch(sessionControllerProvider).valueOrNull?.profile.bonus ?? 0;
  final page = await ref.watch(bonusesPageProvider(1).future);
  Bonus? newest;
  DateTime? newestDate;
  for (final bonus in page.items) {
    final created = bonus.createdAt;
    if (created == null) {
      newest ??= bonus;
      continue;
    }
    if (newestDate == null || created.isAfter(newestDate)) {
      newest = bonus;
      newestDate = created;
    }
  }
  return newest?.clientBonus ?? fallback;
});

final bookingsProvider =
    FutureProvider.autoDispose<List<Booking>>((ref) async {
  return ref.watch(widgetLkRepositoryProvider).bookings(_session(ref));
});

final barcodeProvider =
    FutureProvider.autoDispose<Uint8List?>((ref) async {
  return ref.watch(widgetLkRepositoryProvider).barcode(_session(ref));
});

/// Category whose products are shown in the catalog.
///
/// Mirrors the setting configured in the app menu; kept as a separate provider
/// so screens/tests can depend on the resolved category without the settings
/// controller.
final productsCategoryProvider = Provider<String>((ref) {
  return ref
      .watch(appSettingsProvider.select((settings) => settings.pointsCategory))
      .trim();
});

/// Products of [productsCategoryProvider], fetched from the branch catalog.
///
/// The repository returns the whole branch catalog (the API has no category
/// filter), so the section filter lives here — the single place both the
/// screen and tests observe. An empty category yields an empty list and makes
/// no network request.
final productsProvider = FutureProvider.autoDispose<List<Product>>((ref) async {
  final category = ref.watch(productsCategoryProvider);
  if (category.isEmpty) return const <Product>[];
  final products = await ref.watch(widgetLkRepositoryProvider).productTypes();
  return filterProductsByCategory(products, category);
});
