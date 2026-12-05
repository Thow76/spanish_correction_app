import 'package:flutter/material.dart';

import '../../features/corrections/domain/error_category.dart';
import '../design/app_spacing.dart';
import 'category_square_chip.dart';

/// The Saved screen's filter row: "Clear" first, then one coloured square
/// per category in [categories], one of which can be chosen at a time.
///
/// Shared with an opened chat card in History (build step 4.3), which shows
/// its sittings under the same row.
class CategoryFilterRow extends StatelessWidget {
  const CategoryFilterRow({
    required this.selectedCategory,
    required this.categories,
    required this.onSelected,
    required this.onClear,
    super.key,
  });

  final ErrorCategory? selectedCategory;
  final List<ErrorCategory> categories;
  final ValueChanged<ErrorCategory> onSelected;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: categories.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (context, index) {
          if (index == 0) {
            return ClearFilterChip(
              isSelected: selectedCategory == null,
              onTap: onClear,
            );
          }

          final category = categories[index - 1];
          return CategorySquareChip(
            category: category,
            isSelected: selectedCategory == category,
            onTap: () => onSelected(category),
          );
        },
      ),
    );
  }
}
