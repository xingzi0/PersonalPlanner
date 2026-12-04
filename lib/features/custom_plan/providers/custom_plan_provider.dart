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

  CustomPlanData _replaceRecord(CustomPlanData data, CustomRecord record) {
    final records = [
      ...data.records.where((item) => item.id != record.id),
      record,
    ];
    return data.copyWith(records: records);
  }

  Future<void> setOutcome({
    required String taskId,
    required String slotDate,
    required CustomOutcome outcome,
    String? note,
    String? startTime,
    String? endTime,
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
      final isCompleted = outcome == CustomOutcome.completed;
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
              actionedAt: now,
              startTime: isCompleted ? startTime : null,
              endTime: isCompleted ? endTime : null,
            )
          : existing.copyWith(
              outcome: outcome,
              notes: notes,
              updatedAt: now,
              actionedAt: now,
              startTime: isCompleted ? startTime : null,
              endTime: isCompleted ? endTime : null,
            );
      return _replaceRecord(current, record);
    });
  }

  /// 彻底删除一条成就记录（含统计与备注）。
  Future<void> deleteRecord(String recordId) async {
    await _update(
      (current) => current.copyWith(
        records: current.records.where((item) => item.id != recordId).toList(),
      ),
    );
  }

  Future<void> setRecordTime({
    required String taskId,
    required String slotDate,
    String? startTime,
    String? endTime,
  }) async {
    final now = _repository.nowIso();
    await _update((current) {
      final existing = _findRecord(current, taskId, slotDate);
      if (existing == null) return current;
      return _replaceRecord(
        current,
        existing.copyWith(
          startTime: startTime,
          endTime: endTime,
          updatedAt: now,
        ),
      );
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
      return _replaceRecord(current, next);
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
            CustomNote(
              id: note.id,
              body: trimmed,
              createdAt: note.createdAt,
              isAuto: note.isAuto,
            )
          else
            note,
      ];
      return _replaceRecord(
        current,
        existing.copyWith(notes: notes, updatedAt: now),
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
      return _replaceRecord(
        current,
        existing.copyWith(
          notes: existing.notes.where((note) => note.id != noteId).toList(),
          updatedAt: now,
        ),
      );
    });
  }

  // ---------- 周行动栏备注（与日行动备注互不相干） ----------

  Future<void> addTaskNote({
    required String taskId,
    required String body,
  }) async {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return;
    final now = _repository.nowIso();
    await _update((current) => current.copyWith(tasks: [
          for (final task in current.tasks)
            if (task.id == taskId)
              task.copyWith(
                weekNotes: [
                  ...task.weekNotes,
                  CustomNote(
                    id: _repository.newId(),
                    body: trimmed,
                    createdAt: now,
                  ),
                ],
                updatedAt: now,
              )
            else
              task,
        ]));
  }

  Future<void> updateTaskNote({
    required String taskId,
    required String noteId,
    required String body,
  }) async {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return;
    await _update((current) => current.copyWith(tasks: [
          for (final task in current.tasks)
            if (task.id == taskId)
              task.copyWith(
                weekNotes: [
                  for (final note in task.weekNotes)
                    if (note.id == noteId)
                      CustomNote(
                        id: note.id,
                        body: trimmed,
                        createdAt: note.createdAt,
                      )
                    else
                      note,
                ],
              )
            else
              task,
        ]));
  }

  Future<void> deleteTaskNote({
    required String taskId,
    required String noteId,
  }) async {
    await _update((current) => current.copyWith(tasks: [
          for (final task in current.tasks)
            if (task.id == taskId)
              task.copyWith(
                weekNotes: task.weekNotes
                    .where((note) => note.id != noteId)
                    .toList(),
              )
            else
              task,
        ]));
  }

  /// 跳过并把任务顺延到明天 / 下周。
  ///
  /// 原日期的记录记为「跳过」，并在总结里置顶一条自动备注。
  /// 普通备注复制到新日期，但自动备注不带到新任务栏。
  Future<void> postponeTask({
    required String taskId,
    required String slotDate,
    required String autoNoteText,
  }) async {
    final now = _repository.nowIso();
    await _update((current) {
      final task = current.tasks
          .where((item) => item.id == taskId)
          .firstOrNull;
      if (task == null) return current;
      final existing = _findRecord(current, taskId, slotDate);
      final carriedNotes = (existing?.notes ?? const <CustomNote>[])
          .where((note) => !note.isAuto)
          .toList();
      final oldRecord = (existing ??
              CustomRecord(
                id: _repository.newId(),
                taskId: taskId,
                slotDate: slotDate,
                outcome: CustomOutcome.pending,
                notes: const [],
                deleted: false,
                createdAt: now,
                updatedAt: now,
              ))
          .copyWith(
        outcome: CustomOutcome.skipped,
        notes: [
          CustomNote(
            id: _repository.newId(),
            body: autoNoteText,
            createdAt: now,
            isAuto: true,
          ),
          ...carriedNotes,
        ],
        actionedAt: now,
        startTime: null,
        endTime: null,
        updatedAt: now,
      );

      String newDate;
      String newWeek;
      if (task.kind == CustomTaskKind.weekOnce) {
        newWeek = CustomPlanTime.nextWeek(task.weekStartDate);
        newDate = CustomPlanTime.datesOfWeek(newWeek).first;
      } else {
        newDate = CustomPlanTime.shiftDate(slotDate, 1);
        newWeek = CustomPlanTime.weekKeyForDate(newDate);
      }

      final newRecord = CustomRecord(
        id: _repository.newId(),
        taskId: taskId,
        slotDate: newDate,
        outcome: CustomOutcome.pending,
        notes: [
          for (final note in carriedNotes)
            CustomNote(
              id: _repository.newId(),
              body: note.body,
              createdAt: note.createdAt,
            ),
        ],
        deleted: false,
        createdAt: now,
        updatedAt: now,
      );

      final tasks = [
        for (final item in current.tasks)
          if (item.id == taskId)
            item.copyWith(
              createdDate:
                  task.kind == CustomTaskKind.weekOnce ? newDate : newDate,
              weekStartDate: newWeek,
              createdAt: now,
              updatedAt: now,
            )
          else
            item,
      ];
      var next = current.copyWith(tasks: tasks);
      next = _replaceRecord(next, oldRecord);
      return _replaceRecord(next, newRecord);
    });
  }

  /// 记录面板内的绝对排序位次。
  Future<void> setManualOrder({
    required String panel,
    required String entityId,
    required int rank,
    required bool crossType,
    required String dateKey,
    required String weekKey,
  }) async {
    await _update((current) {
      final key = '$panel:$entityId';
      final orders = Map<String, ManualOrder>.from(current.manualOrders);
      orders[key] = ManualOrder(
        rank: rank,
        dateKey: dateKey,
        weekKey: weekKey,
        crossType: crossType,
      );
      return current.copyWith(manualOrders: orders);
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
        'panel' => colors.copyWith(panel: color),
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
