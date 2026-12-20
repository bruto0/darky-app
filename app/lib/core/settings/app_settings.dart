import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../config/brand.dart';
import '../ui/theme_controller.dart';

/// User-facing display settings that are not tied to a single screen.
///
/// * [showPoints] hides the bonus chip on the account tab.
/// * [pointsCategory] names the catalog that points can be spent on.
/// * [showBranch] controls the branch line in bookings and visit cards.
class AppSettings {
  const AppSettings({
    required this.showPoints,
    required this.pointsCategory,
    this.showBranch = false,
  });

  /// Fallback category for brands without a custom default.
  static const String defaultCategory = 'товары за баллы';

  /// Darky uses a shorter catalog name.
  static const String darkyDefaultCategory = 'за баллы';

  /// Category used when the user leaves the category field empty.
  static String defaultCategoryFor(AppBrand brand) {
    return brand == AppBrand.darky ? darkyDefaultCategory : defaultCategory;
  }

  final bool showPoints;
  final String pointsCategory;
  final bool showBranch;

  AppSettings copyWith({
    bool? showPoints,
    String? pointsCategory,
    bool? showBranch,
  }) {
    return AppSettings(
      showPoints: showPoints ?? this.showPoints,
      pointsCategory: pointsCategory ?? this.pointsCategory,
      showBranch: showBranch ?? this.showBranch,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AppSettings &&
        other.showPoints == showPoints &&
        other.pointsCategory == pointsCategory &&
        other.showBranch == showBranch;
  }

  @override
  int get hashCode => Object.hash(showPoints, pointsCategory, showBranch);
}

final appSettingsProvider =
    NotifierProvider<AppSettingsController, AppSettings>(
      AppSettingsController.new,
    );

class AppSettingsController extends Notifier<AppSettings> {
  static const showPointsKey = 'show_points';
  static const pointsCategoryKey = 'points_category';
  static const showBranchKey = 'show_branch';

  @override
  AppSettings build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final brand = ref.watch(appConfigProvider).brand;

    final storedCategory = prefs.getString(pointsCategoryKey)?.trim();
    return AppSettings(
      showPoints: prefs.getBool(showPointsKey) ?? brand == AppBrand.darky,
      pointsCategory: storedCategory == null || storedCategory.isEmpty
          ? AppSettings.defaultCategoryFor(brand)
          : storedCategory,
      showBranch: prefs.getBool(showBranchKey) ?? false,
    );
  }

  Future<void> save({
    required bool showPoints,
    required String pointsCategory,
  }) async {
    final brand = ref.read(appConfigProvider).brand;
    final trimmed = pointsCategory.trim();
    final category = trimmed.isEmpty
        ? AppSettings.defaultCategoryFor(brand)
        : trimmed;

    state = state.copyWith(showPoints: showPoints, pointsCategory: category);

    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(showPointsKey, showPoints);
    await prefs.setString(pointsCategoryKey, category);
  }

  /// Shows or hides the branch line in bookings and visit cards.
  ///
  /// The setting is shared by both brands and defaults to `false`.
  Future<void> setShowBranch(bool value) async {
    if (state.showBranch == value) return;
    state = state.copyWith(showBranch: value);
    await ref.read(sharedPreferencesProvider).setBool(showBranchKey, value);
  }
}
