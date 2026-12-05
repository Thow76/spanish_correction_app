import 'package:flutter/material.dart';

import '../../../core/enums/language.dart';
import '../../../shared/design/app_colors.dart';
import '../../../shared/design/app_spacing.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/primary_action_button.dart';
import '../../practice/application/guided_practice.dart';
import '../../practice/application/learn_start.dart';
import '../../practice/data/practice_database.dart';
import '../../practice/domain/guided_rules.dart';
import '../../practice/domain/practice_subcategory.dart';
import 'games/games_preview_screen.dart';

/// The three ways of choosing the mistakes for a Guided group.
enum _ChooseBy { category, subcategory, hand }

/// Making a Guided group (slice L, build step L.2; decision G6).
///
/// The learner chooses mistakes by category, by subcategory or by hand from
/// a list; how many (5, 10 or 15, each the most the group holds, or all of
/// them when there are more than 15, split evenly); and, when choosing by category, whether the group is
/// of one kind or mixed. The group is stored and listed at the top of the
/// screen.
///
/// The screen has no rules of its own. Which mistakes are waiting, which
/// sizes are allowed, the even split, which kind a stage starts with and
/// the storing itself all come from step P.9 (`GuidedPractice` and
/// `guided_rules.dart`).
///
/// It is opened from the "Make a group" entry on the games' start screen
/// in Learn (step L.1). It also lists the learner's groups itself, so that
/// a new group can be seen straight away. [onGroupsMade] is called each
/// time groups are stored, so the daily reminder can be set again.
class MakeGroupScreen extends StatefulWidget {
  const MakeGroupScreen({
    required this.database,
    required this.language,
    this.onGroupsMade,
    super.key,
  });

  final PracticeDatabase database;
  final Language language;

  /// Called after one or more groups are stored.
  final VoidCallback? onGroupsMade;

  @override
  State<MakeGroupScreen> createState() => _MakeGroupScreenState();
}

class _MakeGroupScreenState extends State<MakeGroupScreen> {
  late final GuidedPractice _practice = GuidedPractice(widget.database);

  bool _loading = true;
  bool _storing = false;

  /// Every mistake that could go into a new group, oldest first.
  List<PracticeItem> _waiting = const [];

  /// The learner's groups that are still being played.
  List<GuidedGroupSummary> _groups = const [];

  _ChooseBy _chooseBy = _ChooseBy.category;

  /// The stage the group is made at. A group plays one stage at a time.
  int? _stage;

  /// The learner's choice between one kind and mixed, or null while they
  /// have not changed what the stage starts with.
  /// One kind (true) or mixed (false), chosen once for the group, which
  /// keeps it through every stage (decision G14, step L.10). One kind is
  /// where the choice starts, whatever the stage.
  bool _oneKindChoice = true;

  /// The chosen category. In a mixed group, null means every category.
  String? _category;

  PracticeSubcategory? _subcategory;

  /// How many mistakes the group, or groups, will hold.
  int? _count;

  /// The mistakes picked by hand, in the order picked.
  final List<String> _picked = [];

  /// One line about what was just stored, or why nothing was.
  String? _notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final language = widget.language.name;
    final waiting = await _practice.waitingMistakes(language: language);
    final groups = await _practice.guidedGroups(language: language);
    if (!mounted) return;
    setState(() {
      _waiting = waiting;
      _groups = groups;
      _loading = false;
      final stages = _stages;
      if (!stages.contains(_stage)) {
        _stage = stages.isEmpty ? null : stages.first;
      }
    });
  }

  /// The stages that have mistakes waiting, lowest first.
  List<int> get _stages =>
      {for (final item in _waiting) playingStageRank(item.ladderStage)}.toList()
        ..sort();

  /// The waiting mistakes at the chosen stage.
  List<PracticeItem> get _atStage => [
    for (final item in _waiting)
      if (playingStageRank(item.ladderStage) == _stage) item,
  ];

  /// Whether the group is of one kind: the learner's choice. A subcategory
  /// is always one kind.
  bool get _oneKind => _chooseBy == _ChooseBy.subcategory || _oneKindChoice;

  int _waitingIn(String category) =>
      _atStage.where((item) => item.category == category).length;

  int _waitingAs(PracticeSubcategory subcategory) =>
      _atStage.where((item) => item.subcategory == subcategory).length;

  /// How many mistakes the present choice can draw on, or null while the
  /// choice is not complete.
  int? get _available {
    switch (_chooseBy) {
      case _ChooseBy.category:
        if (_category != null) return _waitingIn(_category!);
        return _oneKind ? null : _atStage.length;
      case _ChooseBy.subcategory:
        return _subcategory == null ? null : _waitingAs(_subcategory!);
      case _ChooseBy.hand:
        return null;
    }
  }

  bool get _canStore {
    if (_storing || _stage == null) return false;
    if (_chooseBy == _ChooseBy.hand) return canMakeGroupsFrom(_picked.length);
    final available = _available;
    return available != null &&
        available >= 1 &&
        _count != null &&
        groupCountsOnOffer(available).contains(_count);
  }

  void _resetChoice() {
    _category = null;
    _subcategory = null;
    _count = null;
    _picked.clear();
  }

  Future<void> _store() async {
    if (!_canStore) return;
    setState(() {
      _storing = true;
      _notice = null;
    });
    final language = widget.language.name;
    String notice;
    try {
      final List<PracticeGroup> made;
      if (_chooseBy == _ChooseBy.hand) {
        made = await _practice.makeHandPickedGroups(
          language: language,
          itemIds: List.of(_picked),
        );
      } else {
        made = await _practice.makeSuggestedGroups(
          language: language,
          stage: _stage!,
          count: _count!,
          oneKind: _oneKind,
          category: _chooseBy == _ChooseBy.category ? _category : null,
          subcategory: _chooseBy == _ChooseBy.subcategory ? _subcategory : null,
        );
      }
      notice = made.length == 1
          ? 'Your group is stored. It is in the list above.'
          : 'Your ${made.length} groups are stored. They are in the list '
                'above.';
      _resetChoice();
      widget.onGroupsMade?.call();
    } on GuidedPracticeRefused catch (refused) {
      notice = refused.message;
    }
    await _load();
    if (!mounted) return;
    setState(() {
      _storing = false;
      _notice = notice;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 390),
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.cyan),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      AppHeader(
                        title: 'Make a group',
                        leading: IconButton(
                          tooltip: 'Back',
                          icon: const Icon(
                            Icons.arrow_back,
                            color: AppColors.textPrimary,
                          ),
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      ..._groupsSection(),
                      if (_notice != null) ...[
                        Text(
                          _notice!,
                          key: const ValueKey('make-group-notice'),
                          style: const TextStyle(
                            color: AppColors.mint,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                      ],
                      if (_waiting.isEmpty)
                        const _Body(
                          'There are no mistakes waiting to go into a group. '
                          'Save some from History or from the Check a phrase '
                          'results, and they will appear here.',
                          key: ValueKey('make-group-nothing-waiting'),
                        )
                      else
                        ..._chooser(),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  List<Widget> _groupsSection() {
    if (_groups.isEmpty) return const [];
    return [
      const _Heading('Your groups'),
      for (final summary in _groups)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: _GroupRow(
            summary: summary,
            // Step L.3's way to try the game screens; step L.4 replaces it.
            onTryGames: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) => GamesPreviewScreen(
                  database: widget.database,
                  groupId: summary.group.id,
                ),
              ),
            ),
          ),
        ),
      const SizedBox(height: AppSpacing.lg),
    ];
  }

  List<Widget> _chooser() {
    final stages = _stages;
    return [
      _Body(
        '${_waiting.length} '
        '${_waiting.length == 1 ? 'mistake is' : 'mistakes are'} waiting to '
        'go into a group.',
      ),
      const SizedBox(height: AppSpacing.lg),
      if (stages.length > 1) ...[
        const _Heading('Stage'),
        const _Body('A group plays one stage at a time.'),
        const SizedBox(height: AppSpacing.sm),
        _Choices(
          children: [
            for (final stage in stages)
              _Choice(
                key: ValueKey('make-group-stage-$stage'),
                label: practiceStageName(stage),
                selected: stage == _stage,
                onTap: () => setState(() {
                  _stage = stage;
                  _resetChoice();
                }),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
      ],
      const _Heading('How to choose'),
      _Choices(
        children: [
          _chooseByChoice(_ChooseBy.category, 'By category'),
          _chooseByChoice(_ChooseBy.subcategory, 'By subcategory'),
          _chooseByChoice(_ChooseBy.hand, 'Pick by hand'),
        ],
      ),
      const SizedBox(height: AppSpacing.lg),
      ...switch (_chooseBy) {
        _ChooseBy.category => _byCategory(),
        _ChooseBy.subcategory => _bySubcategory(),
        _ChooseBy.hand => _byHand(),
      },
      const SizedBox(height: AppSpacing.lg),
      PrimaryActionButton(
        key: const ValueKey('make-group-store'),
        label: _storeLabel,
        onPressed: _canStore ? _store : null,
        isLoading: _storing,
      ),
    ];
  }

  String get _storeLabel {
    final count = _chooseBy == _ChooseBy.hand ? _picked.length : _count;
    if (count != null && count > largestGuidedGroup) {
      return 'Make ${suggestedSplit(count).length} groups';
    }
    return 'Make the group';
  }

  Widget _chooseByChoice(_ChooseBy value, String label) => _Choice(
    key: ValueKey('make-group-by-${value.name}'),
    label: label,
    selected: _chooseBy == value,
    onTap: () => setState(() {
      _chooseBy = value;
      _resetChoice();
    }),
  );

  List<Widget> _byCategory() {
    final oneKind = _oneKind;
    return [
      const _Heading('One kind or mixed'),
      _Choices(
        children: [
          _Choice(
            key: const ValueKey('make-group-one-kind'),
            label: 'One kind',
            selected: oneKind,
            onTap: () => setState(() {
              _oneKindChoice = true;
              _count = null;
            }),
          ),
          _Choice(
            key: const ValueKey('make-group-mixed'),
            label: 'Mixed',
            selected: !oneKind,
            onTap: () => setState(() {
              _oneKindChoice = false;
              _count = null;
            }),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.xs),
      _Body(
        oneKind
            ? 'Every mistake in the group comes from the category you choose.'
            : 'The group takes one mistake from each kind in turn. Choose '
                  'every category, or one category to mix its subcategories.',
      ),
      const SizedBox(height: AppSpacing.lg),
      const _Heading('Category'),
      _Choices(
        children: [
          if (!oneKind)
            _Choice(
              key: const ValueKey('make-group-category-all'),
              label: 'Every category (${_atStage.length})',
              selected: _category == null,
              onTap: () => setState(() {
                _category = null;
                _count = null;
              }),
            ),
          for (final category in PracticeCategory.all)
            if (_waitingIn(category) > 0)
              _Choice(
                key: ValueKey('make-group-category-$category'),
                label: '$category (${_waitingIn(category)})',
                selected: _category == category,
                onTap: () => setState(() {
                  _category = category;
                  _count = null;
                }),
              ),
        ],
      ),
      ..._howMany(),
    ];
  }

  List<Widget> _bySubcategory() {
    final withMistakes = [
      for (final subcategory in PracticeSubcategory.values)
        if (_waitingAs(subcategory) > 0) subcategory,
    ];
    return [
      const _Heading('Subcategory'),
      if (withMistakes.isEmpty)
        const _Body(
          'None of the mistakes waiting at this stage has a subcategory. '
          'Choose by category or pick by hand instead.',
        )
      else ...[
        const _Body('A group from one subcategory is always of one kind.'),
        const SizedBox(height: AppSpacing.sm),
        _Choices(
          children: [
            for (final subcategory in withMistakes)
              _Choice(
                key: ValueKey(
                  'make-group-subcategory-${subcategory.storedValue}',
                ),
                label:
                    '${subcategory.category}: ${subcategory.label} '
                    '(${_waitingAs(subcategory)})',
                selected: _subcategory == subcategory,
                onTap: () => setState(() {
                  _subcategory = subcategory;
                  _count = null;
                }),
              ),
          ],
        ),
      ],
      ..._howMany(),
    ];
  }

  /// The choice of 5, 10 or 15 (each the most the group holds) and, above
  /// 15, the offer of the even split.
  List<Widget> _howMany() {
    final available = _available;
    if (available == null) return const [];
    final onOffer = groupCountsOnOffer(available);
    return [
      const SizedBox(height: AppSpacing.lg),
      const _Heading('How many'),
      if (available == 0)
        const _Body(
          'There are no mistakes here yet, so no group can be made.',
          key: ValueKey('make-group-none-here'),
        )
      else
        _Choices(
          children: [
            for (final count in onOffer)
              _Choice(
                key: ValueKey('make-group-count-$count'),
                label: count > largestGuidedGroup ? 'All $count' : '$count',
                selected: _count == count,
                onTap: () => setState(() => _count = count),
              ),
          ],
        ),
      if (_count != null && _count! > largestGuidedGroup) ...[
        const SizedBox(height: AppSpacing.sm),
        _Body(_splitLine(_count!), key: const ValueKey('make-group-split')),
      ],
      if (_count != null &&
          _count! <= largestGuidedGroup &&
          available >= 1 &&
          available < _count!) ...[
        const SizedBox(height: AppSpacing.sm),
        _Body(
          available == 1
              ? '1 mistake is waiting, so this group will hold 1.'
              : '$available mistakes are waiting, so this group will hold '
                    '$available.',
          key: const ValueKey('make-group-holds'),
        ),
      ],
    ];
  }

  List<Widget> _byHand() {
    final picked = _picked.length;
    final String line;
    if (picked > largestGuidedGroup) {
      line = _splitLine(picked);
    } else if (canMakeGroupsFrom(picked)) {
      line =
          '$picked chosen. This makes one group, kept exactly as you '
          'picked it.';
    } else {
      line =
          'None chosen yet. Tap any number of mistakes, from 1 to '
          '$largestGuidedGroup, to make one group; more than '
          '$largestGuidedGroup make several groups.';
    }
    return [
      const _Heading('Mistakes'),
      _Body(line, key: const ValueKey('make-group-picked-line')),
      const SizedBox(height: AppSpacing.sm),
      for (final item in _atStage)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: _MistakeRow(
            key: ValueKey('make-group-mistake-${item.id}'),
            item: item,
            picked: _picked.contains(item.id),
            onTap: () => setState(() {
              if (!_picked.remove(item.id)) _picked.add(item.id);
            }),
          ),
        ),
    ];
  }

  /// The even split offered for more than 15 mistakes, in words.
  String _splitLine(int count) {
    final sizes = suggestedSplit(count);
    final listed = sizes.length == 2
        ? '${sizes.first} and ${sizes.last}'
        : '${sizes.sublist(0, sizes.length - 1).join(', ')} and ${sizes.last}';
    return 'A group holds up to $largestGuidedGroup mistakes, so $count '
        'make ${sizes.length} groups, of $listed.';
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({required this.summary, required this.onTryGames});

  final GuidedGroupSummary summary;

  /// Opens a preview of the game screens on this group's questions.
  final VoidCallback onTryGames;

  @override
  Widget build(BuildContext context) {
    final group = summary.group;
    final opens = summary.unlocksAt;
    return Container(
      key: ValueKey('make-group-group-${group.id}'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cyan.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${practiceStageName(group.stage)} · ${summary.size} mistakes · '
            '${practiceGroupKindName(group)}',
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            opens == null
                ? 'Open'
                : 'Opens on ${MaterialLocalizations.of(context).formatMediumDate(opens)}',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: ValueKey('make-group-try-${group.id}'),
              onPressed: onTryGames,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.cyan,
                padding: EdgeInsets.zero,
              ),
              icon: const Icon(Icons.play_arrow_rounded, size: 20),
              label: const Text('Try the games (preview, changes nothing)'),
            ),
          ),
        ],
      ),
    );
  }
}

class _MistakeRow extends StatelessWidget {
  const _MistakeRow({
    required this.item,
    required this.picked,
    required this.onTap,
    super.key,
  });

  final PracticeItem item;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final kind = item.subcategory == null
        ? item.category
        : '${item.category}: ${item.subcategory!.label}';
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: picked
                  ? AppColors.cyan
                  : AppColors.cyan.withValues(alpha: 0.16),
              width: picked ? 2 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                picked ? Icons.check_box : Icons.check_box_outline_blank,
                color: picked ? AppColors.cyan : AppColors.textSecondary,
                size: 22,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${item.originalPhrase} → ${item.correctedPhrase}',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      item.originalSentence,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      kind,
                      style: const TextStyle(
                        color: AppColors.mint,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Text(
      text,
      style: const TextStyle(
        color: AppColors.textPrimary,
        fontFamily: 'Sora',
        fontSize: 17,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _Body extends StatelessWidget {
  const _Body(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
  );
}

class _Choices extends StatelessWidget {
  const _Choices({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.sm,
    children: children,
  );
}

/// One option among several: outlined, and filled when chosen.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected
            ? AppColors.cyan.withValues(alpha: 0.16)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected
                    ? AppColors.cyan
                    : AppColors.textPrimary.withValues(alpha: 0.24),
                width: selected ? 2 : 1,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: selected
                    ? AppColors.textPrimary
                    : AppColors.textSecondary,
                fontSize: 14,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
