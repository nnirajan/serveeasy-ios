import 'package:material_ui/material_ui.dart';

import '../../../../core/formatting/formatters.dart';
import '../../../../core/theme/app_spacing.dart';

/// What the sheet returns. null fields = no filter.
typedef ServiceFilters = ({
  String? category,
  int? minPriceCents,
  int? maxPriceCents,
});

/// Category + price range picker, shown as a bottom sheet.
///
/// Returns the chosen [ServiceFilters] on Apply/Reset, or null if dismissed
/// (swipe down / tap outside) — the caller then changes nothing.
class FilterSheet extends StatefulWidget {
  const FilterSheet({required this.initial, super.key});

  final ServiceFilters initial;

  /// The API has no categories endpoint, so the app knows the list. A real
  /// backend would provide it (e.g. GET /categories).
  static const categories = [
    'Cleaning',
    'Plumbing',
    'Electrical',
    'Beauty',
    'Gardening',
    'Moving',
  ];

  /// Slider bounds in cents ($0 – $600, steps of $10). A handle at either end
  /// means "no limit" on that side.
  static const minBound = 0;
  static const maxBound = 60000;
  static const _step = 1000;

  /// Opens the sheet over the whole app (including the tab bar).
  static Future<ServiceFilters?> show(
    BuildContext context, {
    required ServiceFilters initial,
  }) {
    return showModalBottomSheet<ServiceFilters>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true, // grows with Dynamic Type instead of clipping
      showDragHandle: true,
      builder: (_) => FilterSheet(initial: initial),
    );
  }

  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  // Local, editable copy: nothing changes until the user taps Apply.
  late String? _category = widget.initial.category;
  late RangeValues _price = RangeValues(
    (widget.initial.minPriceCents ?? FilterSheet.minBound).toDouble(),
    (widget.initial.maxPriceCents ?? FilterSheet.maxBound).toDouble(),
  );

  void _apply() {
    final min = _price.start.round();
    final max = _price.end.round();
    Navigator.of(context).pop<ServiceFilters>((
      category: _category,
      // At the bound = no limit (so "$600" means "$600 and above").
      minPriceCents: min <= FilterSheet.minBound ? null : min,
      maxPriceCents: max >= FilterSheet.maxBound ? null : max,
    ));
  }

  void _reset() => Navigator.of(context).pop<ServiceFilters>((
    category: null,
    minPriceCents: null,
    maxPriceCents: null,
  ));

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final maxLabel = _price.end >= FilterSheet.maxBound
        ? '${Formatters.price(FilterSheet.maxBound)}+'
        : Formatters.price(_price.end.round());

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.l,
          0,
          AppSpacing.l,
          AppSpacing.l,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.m,
          children: [
            Semantics(
              header: true,
              child: Text('Filters', style: text.titleLarge),
            ),
            Text('Category', style: text.titleSmall),
            Wrap(
              spacing: AppSpacing.s,
              runSpacing: AppSpacing.s,
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: _category == null,
                  onSelected: (_) => setState(() => _category = null),
                ),
                for (final category in FilterSheet.categories)
                  ChoiceChip(
                    label: Text(category),
                    selected: _category == category,
                    onSelected: (_) => setState(() => _category = category),
                  ),
              ],
            ),
            Row(
              children: [
                Expanded(child: Text('Price', style: text.titleSmall)),
                Text(
                  '${Formatters.price(_price.start.round())} – $maxLabel',
                  style: text.bodyMedium,
                ),
              ],
            ),
            RangeSlider(
              values: _price,
              min: FilterSheet.minBound.toDouble(),
              max: FilterSheet.maxBound.toDouble(),
              divisions:
                  (FilterSheet.maxBound - FilterSheet.minBound) ~/
                  FilterSheet._step,
              // Spoken by VoiceOver while adjusting each handle.
              labels: RangeLabels(
                Formatters.price(_price.start.round()),
                maxLabel,
              ),
              onChanged: (values) => setState(() => _price = values),
            ),
            Row(
              spacing: AppSpacing.m,
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _reset,
                    child: const Text('Reset'),
                  ),
                ),
                Expanded(
                  child: FilledButton(
                    onPressed: _apply,
                    child: const Text('Apply'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
