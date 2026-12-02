import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/settings/app_settings.dart';
import '../../core/ui/theme.dart';

/// Points settings from the three-dot menu. Nothing changes until the user
/// taps "Сохранить"; "Отмена" closes the dialog and keeps the saved values.
Future<void> showPointsSettingsDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.4),
    builder: (dialogContext) => const PointsSettingsDialog(),
  );
}

class PointsSettingsDialog extends ConsumerStatefulWidget {
  const PointsSettingsDialog({super.key});

  @override
  ConsumerState<PointsSettingsDialog> createState() =>
      _PointsSettingsDialogState();
}

class _PointsSettingsDialogState extends ConsumerState<PointsSettingsDialog> {
  late bool _showPoints;
  late final TextEditingController _categoryController;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(appSettingsProvider);
    _showPoints = settings.showPoints;
    _categoryController = TextEditingController(text: settings.pointsCategory);
  }

  @override
  void dispose() {
    _categoryController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await ref
        .read(appSettingsProvider.notifier)
        .save(
          showPoints: _showPoints,
          pointsCategory: _categoryController.text,
        );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final defaultCategory = AppSettings.defaultCategoryFor(
      ref.watch(appConfigProvider).brand,
    );

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: BorderSide(color: palette.line),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Баллы и товары', style: text.titleLarge),
                  ),
                  IconButton(
                    tooltip: 'Закрыть',
                    onPressed: () => Navigator.of(context).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: palette.bg,
                      minimumSize: const Size(40, 40),
                    ),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: palette.ink2,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'Бонусный чип в шапке профиля',
                style: text.bodySmall?.copyWith(color: palette.muted),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                decoration: BoxDecoration(
                  color: palette.bg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: palette.line),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Показывать баллы',
                        style: text.bodyLarge?.copyWith(
                          color: palette.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Switch(
                      key: const ValueKey('points-settings-show-switch'),
                      value: _showPoints,
                      onChanged: (value) => setState(() => _showPoints = value),
                    ),
                  ],
                ),
              ),
              if (_showPoints) ...[
                const SizedBox(height: 14),
                TextField(
                  key: const ValueKey('points-settings-category-field'),
                  controller: _categoryController,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: 'Категория товаров за баллы',
                    hintText: defaultCategory,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                key: const ValueKey('points-settings-save'),
                onPressed: _save,
                child: const Text('Сохранить'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Отмена'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
