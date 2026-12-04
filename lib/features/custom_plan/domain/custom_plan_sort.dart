import 'custom_plan.dart';

/// 统一处理默认顺序 + 面板内手动绝对位次的工具。
class CustomPlanSort {
  static const String dayAction = 'dayAction';
  static const String dayAchievement = 'dayAchievement';
  static const String weekAction = 'weekAction';
  static const String weekAchievement = 'weekAchievement';

  static DateTime get _now => DateTime.now();
  static String get _today => CustomPlanTime.dateKey(_now);

  static bool _orderValid(ManualOrder order, String dateKey, String weekKey) {
    if (order.crossType) return order.dateKey == dateKey;
    return order.weekKey == '*' ||
        order.weekKey == weekKey ||
        order.dateKey == dateKey;
  }

  static List<T> _applyManual<T>(
    List<T> source, {
    required CustomPlanData data,
    required String panel,
    required String Function(T item) id,
    required String dateKey,
    required String weekKey,
  }) {
    final result = List<T>.from(source);
    final entries = <ManualOrder, T>{};
    for (final item in result) {
      final order = data.manualOrders['$panel:${id(item)}'];
      if (order == null || !_orderValid(order, dateKey, weekKey)) continue;
      entries[order] = item;
    }
    for (final item in entries.values) {
      result.removeWhere((candidate) => id(candidate) == id(item));
    }
    final sortedOrders = entries.keys.toList()
      ..sort((a, b) => a.rank.compareTo(b.rank));
    for (final order in sortedOrders) {
      final item = entries[order] as T;
      final index = order.rank < result.length ? order.rank : result.length;
      result.insert(index, item);
    }
    return result;
  }

  static int _dayKindRank(CustomTaskKind kind) => switch (kind) {
        CustomTaskKind.day => 0,
        CustomTaskKind.weekDaily => 1,
        CustomTaskKind.daily => 2,
        CustomTaskKind.weekOnce => 3,
      };

  static List<CustomTask> dayTasks(
    CustomPlanData data,
    String dateKey, {
    bool includeDeleted = false,
  }) {
    final weekKey = CustomPlanTime.weekKeyForDate(dateKey);
    final tasks = data.tasks
        .where((task) => includeDeleted || !task.deleted)
        .where((task) {
      return switch (task.kind) {
        CustomTaskKind.daily => task.createdDate.compareTo(dateKey) <= 0,
        CustomTaskKind.day => task.createdDate == dateKey,
        CustomTaskKind.weekDaily =>
          task.weekStartDate == weekKey &&
              task.createdDate.compareTo(dateKey) <= 0,
        CustomTaskKind.weekOnce => false,
      };
    }).toList()
      ..sort((a, b) {
        final byKind = _dayKindRank(a.kind).compareTo(_dayKindRank(b.kind));
        if (byKind != 0) return byKind;
        return a.createdAt.compareTo(b.createdAt);
      });
    return _applyManual(
      tasks,
      data: data,
      panel: dayAction,
      id: (task) => task.id,
      dateKey: dateKey,
      weekKey: weekKey,
    );
  }

  static List<CustomTask> weekTasks(
    CustomPlanData data,
    String weekKey, {
    bool includeDeleted = false,
  }) {
    final tasks = data.tasks
        .where((task) => includeDeleted || !task.deleted)
        .where(
          (task) =>
              task.weekStartDate == weekKey &&
              (task.kind == CustomTaskKind.weekOnce ||
                  task.kind == CustomTaskKind.weekDaily),
        )
        .toList()
      ..sort((a, b) {
        final aRank = a.kind == CustomTaskKind.weekOnce ? 0 : 1;
        final bRank = b.kind == CustomTaskKind.weekOnce ? 0 : 1;
        final byKind = aRank.compareTo(bRank);
        if (byKind != 0) return byKind;
        return a.createdAt.compareTo(b.createdAt);
      });
    final dateKey = CustomPlanTime.datesOfWeek(weekKey).first;
    return _applyManual(
      tasks,
      data: data,
      panel: weekAction,
      id: (task) => task.id,
      dateKey: dateKey,
      weekKey: weekKey,
    );
  }

  static CustomRecord? recordFor(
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

  static CustomRecord? recordInWeek(
    CustomPlanData data,
    String taskId,
    String weekKey,
  ) {
    final dates = CustomPlanTime.datesOfWeek(weekKey);
    for (final record in data.records) {
      if (!record.deleted &&
          record.taskId == taskId &&
          dates.contains(record.slotDate)) {
        return record;
      }
    }
    return null;
  }

  static List<CustomRecord> dayRecords(
    CustomPlanData data,
    String dateKey,
    CustomOutcome outcome,
  ) {
    final result = data.records
        .where((record) =>
            !record.deleted &&
            record.slotDate == dateKey &&
            record.outcome == outcome)
        .toList()
      ..sort((a, b) {
        if (outcome == CustomOutcome.completed) {
          if (a.startTime == null && b.startTime != null) return -1;
          if (a.startTime != null && b.startTime == null) return 1;
          if (a.startTime != null && b.startTime != null) {
            final startCompare = a.startTime!.compareTo(b.startTime!);
            if (startCompare != 0) return startCompare;
          }
        }
        return (a.actionedAt ?? '').compareTo(b.actionedAt ?? '');
      });
    return _applyManual(
      result,
      data: data,
      panel: dayAchievement,
      id: (record) => record.id,
      dateKey: dateKey,
      weekKey: CustomPlanTime.weekKeyForDate(dateKey),
    );
  }

  /// 统计一条任务在某周的数据。
  ///
  /// 完成 / 跳过在操作后立即计入；未完成只在过了次日 4 点后计入。
  /// 当天还没操作且没结束，不进入分母。
  static ({int completed, int skipped, int pending, int total}) statsForTask(
    CustomPlanData data,
    CustomTask task,
    String weekKey,
  ) {
    var completed = 0;
    var skipped = 0;
    var pending = 0;
    for (final date in CustomPlanTime.datesOfWeek(weekKey)) {
      if (date.compareTo(task.createdDate) < 0) continue;
      if (date.compareTo(_today) > 0) continue;
      final record = recordFor(data, task.id, date);
      if (record != null && record.outcome == CustomOutcome.completed) {
        completed++;
        continue;
      }
      if (record != null && record.outcome == CustomOutcome.skipped) {
        skipped++;
        continue;
      }
      if (CustomPlanTime.isEnded(date, _now)) {
        pending++;
      }
    }
    return (
      completed: completed,
      skipped: skipped,
      pending: pending,
      total: completed + skipped + pending,
    );
  }

  static List<CustomTask> statsTasks(
    CustomPlanData data,
    String weekKey,
    CustomTaskKind kind,
  ) {
    final tasks = data.tasks
        .where((task) => !task.deleted && task.kind == kind)
        .where(
          (task) => kind == CustomTaskKind.daily
              ? task.createdDate.compareTo(
                      CustomPlanTime.datesOfWeek(weekKey).last) <=
                  0
              : task.weekStartDate == weekKey,
        )
        .toList();
    if (kind == CustomTaskKind.daily) {
      final first = CustomPlanTime.datesOfWeek(weekKey).first;
      tasks.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      return _applyManual(
        tasks,
        data: data,
        panel: dayAction,
        id: (task) => task.id,
        dateKey: first,
        weekKey: '*',
      );
    }
    // 统计行只包含本周持续任务，不能把同在周行动栏里的本周单次任务算进去。
    return weekTasks(
      data,
      weekKey,
    ).where((task) => task.kind == CustomTaskKind.weekDaily).toList();
  }
}

/// 本周成就 / 周总结「已完成」栏中的一条记录。
class WeekAchievementEntry {
  final CustomRecord? record;
  final CustomTask? statsTask;

  const WeekAchievementEntry.record(this.record) : statsTask = null;
  const WeekAchievementEntry.stats(this.statsTask) : record = null;

  String get id => record?.id ?? 'stats:${statsTask!.id}';
}
