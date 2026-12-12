import 'package:flutter/material.dart';

import '../models/lens.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

class SelectLensesScreen extends StatefulWidget {
  const SelectLensesScreen({
    super.key,
    required this.appState,
    required this.onSaved,
    this.isModal = false,
  });

  final AppState appState;
  final VoidCallback onSaved;
  final bool isModal;

  @override
  State<SelectLensesScreen> createState() => _SelectLensesScreenState();
}

class _SelectLensesScreenState extends State<SelectLensesScreen> {
  late List<String> _selected;

  @override
  void initState() {
    super.initState();
    _selected = List<String>.from(widget.appState.selectedLensIds);
  }

  bool get _isAtMax => _selected.length >= kMaxSelectedLenses;

  void _toggle(String id) {
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else if (!_isAtMax) {
        _selected.add(id);
      }
    });
  }

  void _applyDefaults() {
    setState(() {
      _selected = List<String>.from(kDefaultLensIds);
    });
  }

  void _reorderSelected(int oldIndex, int newIndex) {
    setState(() {
      final moved = _selected.removeAt(oldIndex);
      _selected.insert(newIndex.clamp(0, _selected.length), moved);
    });
  }

  Future<void> _save() async {
    if (_selected.isEmpty) return;
    await widget.appState.saveSelectedLenses(_selected);
    widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final grouped = groupedLensCatalog();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Pick Your 5 Lenses',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        automaticallyImplyLeading: widget.isModal,
        actions: [
          TextButton(
            onPressed: _applyDefaults,
            child: Text(
              'Recommended 5',
              style: TextStyle(
                color: p.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(
                  bottom: BorderSide(color: p.border),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '${_selected.length} / $kMaxSelectedLenses selected',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: _isAtMax ? p.accent : p.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Row(
                          children: List.generate(kMaxSelectedLenses, (i) {
                            final filled = i < _selected.length;
                            return Expanded(
                              child: Container(
                                height: 5,
                                margin: const EdgeInsets.only(right: 6),
                                decoration: BoxDecoration(
                                  color: filled ? p.accent : p.border,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _isAtMax
                        ? '5 of 5 active — uncheck one to unlock the remaining options.'
                        : 'Choose up to 5 feeds to keep your screen focused and noise-free.',
                    style: TextStyle(
                      fontSize: 12,
                      color: _isAtMax
                          ? p.accent.withValues(alpha: 0.9)
                          : p.textSecondary,
                    ),
                  ),
                  if (_selected.length >= 2) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          Icons.drag_indicator_rounded,
                          size: 14,
                          color: p.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Hold & drag to reorder your tab order',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: p.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 36,
                      child: ReorderableListView.builder(
                        scrollDirection: Axis.horizontal,
                        buildDefaultDragHandles: true,
                        proxyDecorator: (child, index, animation) => Material(
                          color: Colors.transparent,
                          child: ScaleTransition(
                            scale: animation.drive(
                              Tween<double>(begin: 1.0, end: 1.06),
                            ),
                            child: child,
                          ),
                        ),
                        onReorderItem: _reorderSelected,
                        itemCount: _selected.length,
                        itemBuilder: (context, idx) {
                          final lens = findLensById(_selected[idx]);
                          if (lens == null) {
                            return SizedBox.shrink(
                              key: ValueKey('missing_$_selected[idx]'),
                            );
                          }
                          return Container(
                            key: ValueKey('order_${lens.id}'),
                            margin: EdgeInsets.only(
                              right: idx == _selected.length - 1 ? 0 : 8,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: p.accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: p.accent.withValues(alpha: 0.5),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${idx + 1}.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: p.accent,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  lens.shortLabel,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: p.textPrimary,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.drag_handle_rounded,
                                  size: 14,
                                  color: p.textMuted,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                children: [
                  for (final entry in grouped.entries) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 8),
                      child: Text(
                        entry.key.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.9,
                          color: p.textMuted,
                        ),
                      ),
                    ),
                    for (final lens in entry.value)
                      _LensOptionCard(
                        lens: lens,
                        selected: _selected.contains(lens.id),
                        disabled: _isAtMax && !_selected.contains(lens.id),
                        onTap: () => _toggle(lens.id),
                      ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),

            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: BoxDecoration(
                color: p.surface,
                border: Border(top: BorderSide(color: p.border)),
              ),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _selected.isEmpty ? null : _save,
                  child: Text(
                    _selected.length == kMaxSelectedLenses
                        ? 'Lock In My 5'
                        : 'Continue (${_selected.length}/$kMaxSelectedLenses)',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LensOptionCard extends StatelessWidget {
  const _LensOptionCard({
    required this.lens,
    required this.selected,
    required this.disabled,
    required this.onTap,
  });

  final LensOption lens;
  final bool selected;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: disabled ? 0.36 : 1.0,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          onTap: disabled ? null : onTap,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: selected
                  ? p.accent.withValues(alpha: 0.08)
                  : p.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? p.accent : p.border,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: selected
                        ? p.accent.withValues(alpha: 0.18)
                        : p.surfaceHigh,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    lens.icon,
                    size: 20,
                    color: selected ? p.accent : p.textSecondary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              lens.title,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                                color: p.textPrimary,
                              ),
                            ),
                          ),
                          if (lens.isPro) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: p.violet.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: p.violet.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Text(
                                'PRO',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: p.violet,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        lens.description,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: p.textSecondary,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: selected ? p.accent : p.textMuted,
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
