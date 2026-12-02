import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/database_provider.dart';
import '../data/custom_plan_repository.dart';
import '../domain/custom_plan.dart';

final customPlanProvider =
    AsyncNotifierProvider<CustomPlanNotifier, CustomPlanData>(
      CustomPlanNotifier.new,
    );

class CustomPlanNotifier extends AsyncNotifier<CustomPlanData> {
  late final CustomPlanRepository _repository;

  @override
  Future<CustomPlanData> build() async {
    final db = ref.watch(appDatabaseProvider);
    _repository = CustomPlanRepository(db);
    return _repository.load();
  }

  Future<void> _update(
    CustomPlanData Function(CustomPlanData current) mutate,
  ) async {
    final previous = state.value;
    if (previous == null) return;
    final next = mutate(previous);
    state = AsyncData(next);
    try {
      await _repository.save(next);
    } catch (_) {
      state = AsyncData(previous);
      rethrow;
    }
  }

  Future<void> addTask({
    required String title,
    required CustomTaskKind kind,
    required String dateKey,
    required String weekKey,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    final now = _repository.nowIso();
    final task = CustomTask(
      id: _repository.newId(),
      title: trimmed,
      kind: kind,
      createdDate: dateKey,
      weekStartDate: weekKey,
      deleted: false,
      createdAt: now,
      updatedAt: now,
    );
    await _update(
      (current) => current.copyWith(tasks: [...current.tasks, task]),
    );
  }

  Future<void> deleteTask(String taskId) async {
    final now = _repository.nowIso();
    await _update(
      (current) => current.copyWith(
        tasks: [
          for (final task in current.tasks)
            if (task.id == taskId)
              task.copyWith(deleted: true, updatedAt: now)
            else
              task,
        ],
      ),
    );
  }

  CustomRecord? _findRecord(
    CustomPlanData data,
    String taskId,
    String slotDate,
  ) {
    for (final record in data.records) {
      if (!record.deleted &&
          record.taskId == taskId &&
          record.slotDate == slotDate) {
        return record;
      }
    }
    return null;
  }

  Future<void> setOutcome({
    required String taskId,
    required String slotDate,
    required CustomOutcome outcome,
    String? note,
  }) async {
    final now = _repository.nowIso();
    await _update((current) {
      final existing = _findRecord(current, taskId, slotDate);
      final notes = [...?existing?.notes];
      final trimmedNote = note?.trim() ?? '';
      if (trimmedNote.isNotEmpty) {
        notes.add(
          CustomNote(
            id: _repository.newId(),
            body: trimmedNote,
            createdAt: now,
          ),
        );
      }
      final record = existing == null
          ? CustomRecord(
              id: _repository.newId(),
              taskId: taskId,
              slotDate: slotDate,
              outcome: outcome,
              notes: notes,
              deleted: false,
              createdAt: now,
              updatedAt: now,
            )
          : existing.copyWith(outcome: outcome, notes: notes, updatedAt: now);
      final records = [
        ...current.records.where((item) => item.id != record.id),
        record,
      ];
      return current.copyWith(records: records);
    });
  }

  Future<void> addNote({
    required String taskId,
    required String slotDate,
    required String body,
  }) async {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return;
    final now = _repository.nowIso();
    await _update((current) {
      final existing = _findRecord(current, taskId, slotDate);
      final record =
          existing ??
          CustomRecord(
            id: _repository.newId(),
            taskId: taskId,
            slotDate: slotDate,
            outcome: CustomOutcome.pending,
            notes: const [],
            deleted: false,
            createdAt: now,
            updatedAt: now,
          );
      final next = record.copyWith(
        notes: [
          ...record.notes,
          CustomNote(id: _repository.newId(), body: trimmed, createdAt: now),
        ],
        updatedAt: now,
      );
      return current.copyWith(
        records: [...current.records.where((item) => item.id != next.id), next],
      );
    });
  }

  Future<void> updateNote({
    required String taskId,
    required String slotDate,
    required String noteId,
    required String body,
  }) async {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return;
    await _update((current) {
      final existing = _findRecord(current, taskId, slotDate);
      if (existing == null) return current;
      final now = _repository.nowIso();
      final notes = [
        for (final note in existing.notes)
          if (note.id == noteId)
            CustomNote(id: note.id, body: trimmed, createdAt: note.createdAt)
          else
            note,
      ];
      final next = existing.copyWith(notes: notes, updatedAt: now);
      return current.copyWith(
        records: [
          ...current.records.where((item) => item.id != next.id),
          next,
        ],
      );
    });
  }

  Future<void> deleteNote({
    required String taskId,
    required String slotDate,
    required String noteId,
  }) async {
    await _update((current) {
      final existing = _findRecord(current, taskId, slotDate);
      if (existing == null) return current;
      final now = _repository.nowIso();
      final next = existing.copyWith(
        notes: existing.notes.where((note) => note.id != noteId).toList(),
        updatedAt: now,
      );
      return current.copyWith(
        records: [
          ...current.records.where((item) => item.id != next.id),
          next,
        ],
      );
    });
  }

  Future<void> saveSummary({required String key, required String text}) async {
    final now = _repository.nowIso();
    await _update(
      (current) => current.copyWith(
        summaries: [
          ...current.summaries.where((item) => item.key != key),
          CustomSummary(key: key, text: text, updatedAt: now),
        ],
      ),
    );
  }

  Future<void> deleteSummary(String key) async {
    await _update(
      (current) => current.copyWith(
        summaries: current.summaries.where((item) => item.key != key).toList(),
      ),
    );
  }

  Future<void> setPanelColor(String key, int color) async {
    await _update(
      (current) => current.copyWith(
        colors: _patchColors(current.colors, key, color, panel: true),
      ),
    );
  }

  Future<void> setTaskColor(String key, int color) async {
    await _update(
      (current) => current.copyWith(
        colors: _patchColors(current.colors, key, color, panel: false),
      ),
    );
  }

  CustomPlanColors _patchColors(
    CustomPlanColors colors,
    String key,
    int color, {
    required bool panel,
  }) {
    if (panel) {
      return switch (key) {
        'header' => colors.copyWith(header: color),
        'dayAction' => colors.copyWith(dayAction: color),
        'dayAchievement' => colors.copyWith(dayAchievement: color),
        'weekAction' => colors.copyWith(weekAction: color),
        'weekAchievement' => colors.copyWith(weekAchievement: color),
        _ => colors,
      };
    }
    return switch (key) {
      'dailyTask' => colors.copyWith(dailyTask: color),
      'dayTask' => colors.copyWith(dayTask: color),
      'weekDailyTask' => colors.copyWith(weekDailyTask: color),
      'weekOnceTask' => colors.copyWith(weekOnceTask: color),
      _ => colors,
    };
  }
}
