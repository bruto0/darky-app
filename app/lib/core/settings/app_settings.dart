import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../config/brand.dart';
import '../ui/theme_controller.dart';

/// User-facing display settings that are not tied to a single screen.
///
/// * [showPoints] hides the bonus chip on the account tab.
/// * [pointsCategory] names the catalog that points can be spent on.
class AppSettings {
  const AppSettings({required this.showPoints, required this.pointsCategory});

  /// Category used when the user leaves the field empty.
  static const String defaultCategory = 'товары за баллы';

  final bool showPoints;
  final String pointsCategory;

  AppSettings copyWith({bool? showPoints, String? pointsCategory}) {
    return AppSettings(
      showPoints: showPoints ?? this.showPoints,
      pointsCategory: pointsCategory ?? this.pointsCategory,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AppSettings &&
        other.showPoints == showPoints &&
        other.pointsCategory == pointsCategory;
  }

  @override
  int get hashCode => Object.hash(showPoints, pointsCategory);
}

final appSettingsProvider =
    NotifierProvider<AppSettingsController, AppSettings>(
      AppSettingsController.new,
    );

class AppSettingsController extends Notifier<AppSettings> {
  static const showPointsKey = 'show_points';
  static const pointsCategoryKey = 'points_category';

  @override
  AppSettings build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final brand = ref.watch(appConfigProvider).brand;

    final storedCategory = prefs.getString(pointsCategoryKey)?.trim();
    return AppSettings(
      showPoints: prefs.getBool(showPointsKey) ?? brand == AppBrand.darky,
      pointsCategory: storedCategory == null || storedCategory.isEmpty
          ? AppSettings.defaultCategory
          : storedCategory,
    );
  }

  Future<void> save({
    required bool showPoints,
    required String pointsCategory,
  }) async {
    final trimmed = pointsCategory.trim();
    final category = trimmed.isEmpty ? AppSettings.defaultCategory : trimmed;

    state = AppSettings(showPoints: showPoints, pointsCategory: category);

    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(showPointsKey, showPoints);
    await prefs.setString(pointsCategoryKey, category);
  }
}
