import 'package:flutter_riverpod/flutter_riverpod.dart';

/// In-memory expansion state of the visit month groups.
///
/// The state intentionally is **not** persisted to disk: it lives until the
/// application process is killed, as required. Switching tabs does not reset it.
class VisitExpansionState {
  const VisitExpansionState({
    this.initialized = false,
    this.expanded = const <String>{},
  });

  final bool initialized;
  final Set<String> expanded;

  VisitExpansionState copyWith({
    bool? initialized,
    Set<String>? expanded,
  }) {
    return VisitExpansionState(
      initialized: initialized ?? this.initialized,
      expanded: expanded ?? this.expanded,
    );
  }
}

class VisitExpansionController extends Notifier<VisitExpansionState> {
  @override
  VisitExpansionState build() => const VisitExpansionState();

  void initializeWith(String oldestGroupKey) {
    if (state.initialized) return;
    state = VisitExpansionState(
      initialized: true,
      expanded: {oldestGroupKey},
    );
  }

  void toggle(String groupKey) {
    final next = Set<String>.from(state.expanded);
    if (!next.add(groupKey)) {
      next.remove(groupKey);
    }
    state = VisitExpansionState(initialized: true, expanded: next);
  }
}

final visitExpansionProvider =
    NotifierProvider<VisitExpansionController, VisitExpansionState>(
      VisitExpansionController.new,
    );
