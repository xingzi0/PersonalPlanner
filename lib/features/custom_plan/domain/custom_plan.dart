import 'dart:convert';

import 'package:flutter/material.dart';

/// 用户自定义计划的领域模型。
///
/// 所有记录都保留稳定 id、createdAt/updatedAt 和 deleted 标记，
/// 以便将来接入同步时直接复用。
enum CustomTaskKind { daily, day, weekDaily, weekOnce }

enum CustomOutcome { pending, completed, skipped }

extension CustomTaskKindX on CustomTaskKind {
  String get wireName => switch (this) {
    CustomTaskKind.daily => 'daily',
    CustomTaskKind.day => 'day',
    CustomTaskKind.weekDaily => 'weekDaily',
    CustomTaskKind.weekOnce => 'weekOnce',
  };

  String get label => switch (this) {
    CustomTaskKind.daily => '日常任务',
    CustomTaskKind.day => '今日任务',
    CustomTaskKind.weekDaily => '本周持续任务',
    CustomTaskKind.weekOnce => '本周单次任务',
  };

  static CustomTaskKind fromWire(String value) => switch (value) {
    'daily' => CustomTaskKind.daily,
    'day' => CustomTaskKind.day,
    'weekDaily' => CustomTaskKind.weekDaily,
    'weekOnce' => CustomTaskKind.weekOnce,
    _ => CustomTaskKind.day,
  };
}

extension CustomOutcomeX on CustomOutcome {
  String get wireName => switch (this) {
    CustomOutcome.pending => 'pending',
    CustomOutcome.completed => 'completed',
    CustomOutcome.skipped => 'skipped',
  };

  String get label => switch (this) {
    CustomOutcome.pending => '未完成',
    CustomOutcome.completed => '已完成',
    CustomOutcome.skipped => '已跳过',
  };

  static CustomOutcome fromWire(String value) => switch (value) {
    'completed' => CustomOutcome.completed,
    'skipped' => CustomOutcome.skipped,
    _ => CustomOutcome.pending,
  };
}

class CustomNote {
  final String id;
  final String body;
  final String createdAt;
  final bool isAuto;

  const CustomNote({
    required this.id,
    required this.body,
    required this.createdAt,
    this.isAuto = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'body': body,
    'createdAt': createdAt,
    'isAuto': isAuto,
  };

  factory CustomNote.fromJson(Map<String, dynamic> json) => CustomNote(
    id: json['id'] as String? ?? '',
    body: json['body'] as String? ?? '',
    createdAt: json['createdAt'] as String? ?? '',
    isAuto: json['isAuto'] as bool? ?? false,
  );
}

/// 面板内的手动排序位置。
///
/// [panel] 取值为 dayAction / dayAchievement / weekAction / weekAchievement。
/// [crossType] 为 true 表示这是一次跨任务类型拖动，只在 [dateKey] 当天有效，
/// 第二天凌晨 4 点后自动失效；否则日常任务一直有效，周任务只在本周有效。
class ManualOrder {
  final int rank;
  final String dateKey;
  final String weekKey;
  final bool crossType;

  const ManualOrder({
    required this.rank,
    required this.dateKey,
    required this.weekKey,
    this.crossType = false,
  });

  Map<String, dynamic> toJson() => {
    'rank': rank,
    'dateKey': dateKey,
    'weekKey': weekKey,
    'crossType': crossType,
  };

  factory ManualOrder.fromJson(Map<String, dynamic> json) => ManualOrder(
    rank: (json['rank'] as num?)?.toInt() ?? 0,
    dateKey: json['dateKey'] as String? ?? '',
    weekKey: json['weekKey'] as String? ?? '',
    crossType: json['crossType'] as bool? ?? false,
  );
}

class CustomTask {
  final String id;
  final String title;
  final CustomTaskKind kind;
  final String createdDate;
  final String weekStartDate;
  final bool deleted;
  final String createdAt;
  final String updatedAt;
  /// 周行动栏里为本周持续任务单独管理的备注，与日行动备注互不相干。
  final List<CustomNote> weekNotes;

  const CustomTask({
    required this.id,
    required this.title,
    required this.kind,
    required this.createdDate,
    required this.weekStartDate,
    required this.deleted,
    required this.createdAt,
    required this.updatedAt,
    this.weekNotes = const [],
  });

  CustomTask copyWith({
    String? title,
    bool? deleted,
    String? updatedAt,
    String? createdDate,
    String? weekStartDate,
    String? createdAt,
    List<CustomNote>? weekNotes,
  }) => CustomTask(
        id: id,
        title: title ?? this.title,
        kind: kind,
        createdDate: createdDate ?? this.createdDate,
        weekStartDate: weekStartDate ?? this.weekStartDate,
        deleted: deleted ?? this.deleted,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        weekNotes: weekNotes ?? this.weekNotes,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'kind': kind.wireName,
    'createdDate': createdDate,
    'weekStartDate': weekStartDate,
    'deleted': deleted,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'weekNotes': weekNotes.map((note) => note.toJson()).toList(),
  };

  factory CustomTask.fromJson(Map<String, dynamic> json) => CustomTask(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    kind: CustomTaskKindX.fromWire(json['kind'] as String? ?? 'day'),
    createdDate: json['createdDate'] as String? ?? '',
    weekStartDate: json['weekStartDate'] as String? ?? '',
    deleted: json['deleted'] as bool? ?? false,
    createdAt: json['createdAt'] as String? ?? '',
    updatedAt: json['updatedAt'] as String? ?? '',
    weekNotes: (json['weekNotes'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(CustomNote.fromJson)
        .toList(),
  );
}

class CustomRecord {
  final String id;
  final String taskId;
  final String slotDate;
  final CustomOutcome outcome;
  final List<CustomNote> notes;
  final bool deleted;
  final String createdAt;
  final String updatedAt;
  /// 完成 / 跳过时的操作时间（UTC ISO），用于同开始时间的排序。
  final String? actionedAt;
  /// 完成记录的时间段，属于这次完成，不属于某条备注。
  final String? startTime;
  final String? endTime;

  const CustomRecord({
    required this.id,
    required this.taskId,
    required this.slotDate,
    required this.outcome,
    required this.notes,
    required this.deleted,
    required this.createdAt,
    required this.updatedAt,
    this.actionedAt,
    this.startTime,
    this.endTime,
  });

  CustomRecord copyWith({
    CustomOutcome? outcome,
    List<CustomNote>? notes,
    bool? deleted,
    String? updatedAt,
    String? actionedAt,
    String? startTime,
    String? endTime,
  }) => CustomRecord(
    id: id,
    taskId: taskId,
    slotDate: slotDate,
    outcome: outcome ?? this.outcome,
    notes: notes ?? this.notes,
    deleted: deleted ?? this.deleted,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    actionedAt: actionedAt ?? this.actionedAt,
    startTime: startTime ?? this.startTime,
    endTime: endTime ?? this.endTime,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'taskId': taskId,
    'slotDate': slotDate,
    'outcome': outcome.wireName,
    'notes': notes.map((note) => note.toJson()).toList(),
    'deleted': deleted,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'actionedAt': actionedAt,
    'startTime': startTime,
    'endTime': endTime,
  };

  factory CustomRecord.fromJson(Map<String, dynamic> json) => CustomRecord(
    id: json['id'] as String? ?? '',
    taskId: json['taskId'] as String? ?? '',
    slotDate: json['slotDate'] as String? ?? '',
    outcome: CustomOutcomeX.fromWire(json['outcome'] as String? ?? 'pending'),
    notes: (json['notes'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(CustomNote.fromJson)
        .toList(),
    deleted: json['deleted'] as bool? ?? false,
    createdAt: json['createdAt'] as String? ?? '',
    updatedAt: json['updatedAt'] as String? ?? '',
    actionedAt: json['actionedAt'] as String?,
    startTime: json['startTime'] as String?,
    endTime: json['endTime'] as String?,
  );
}

class CustomSummary {
  final String key;
  final String text;
  final String updatedAt;

  const CustomSummary({
    required this.key,
    required this.text,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
    'key': key,
    'text': text,
    'updatedAt': updatedAt,
  };

  factory CustomSummary.fromJson(Map<String, dynamic> json) => CustomSummary(
    key: json['key'] as String? ?? '',
    text: json['text'] as String? ?? '',
    updatedAt: json['updatedAt'] as String? ?? '',
  );
}

class CustomPlanColors {
  final int header;
  /// 四个面板共用的统一颜色；为空字符串以外的旧数据回退到原面板色。
  final int? panel;
  final int dayAction;
  final int dayAchievement;
  final int weekAction;
  final int weekAchievement;
  final int dailyTask;
  final int dayTask;
  final int weekDailyTask;
  final int weekOnceTask;

  const CustomPlanColors({
    this.header = 0xFFE8EAF6,
    this.panel,
    this.dayAction = 0xFFF3F6FF,
    this.dayAchievement = 0xFFE8F5E9,
    this.weekAction = 0xFFFFF4E0,
    this.weekAchievement = 0xFFF3E5F5,
    this.dailyTask = 0xFF5C6BC0,
    this.dayTask = 0xFF26A69A,
    this.weekDailyTask = 0xFFFF8F00,
    this.weekOnceTask = 0xFFEC407A,
  });

  CustomPlanColors copyWith({
    int? header,
    int? panel,
    int? dayAction,
    int? dayAchievement,
    int? weekAction,
    int? weekAchievement,
    int? dailyTask,
    int? dayTask,
    int? weekDailyTask,
    int? weekOnceTask,
  }) => CustomPlanColors(
    header: header ?? this.header,
    panel: panel ?? this.panel,
    dayAction: dayAction ?? this.dayAction,
    dayAchievement: dayAchievement ?? this.dayAchievement,
    weekAction: weekAction ?? this.weekAction,
    weekAchievement: weekAchievement ?? this.weekAchievement,
    dailyTask: dailyTask ?? this.dailyTask,
    dayTask: dayTask ?? this.dayTask,
    weekDailyTask: weekDailyTask ?? this.weekDailyTask,
    weekOnceTask: weekOnceTask ?? this.weekOnceTask,
  );

  Color get headerColor => Color(header);
  /// 四个面板统一使用的颜色；未设置时回退到旧的日行动面板色。
  Color get panelColor => Color(panel ?? dayAction);
  Color get dayActionColor => Color(dayAction);
  Color get dayAchievementColor => Color(dayAchievement);
  Color get weekActionColor => Color(weekAction);
  Color get weekAchievementColor => Color(weekAchievement);
  Color get dailyTaskColor => Color(dailyTask);
  Color get dayTaskColor => Color(dayTask);
  Color get weekDailyTaskColor => Color(weekDailyTask);
  Color get weekOnceTaskColor => Color(weekOnceTask);

  Color taskColor(CustomTaskKind kind) => switch (kind) {
    CustomTaskKind.daily => dailyTaskColor,
    CustomTaskKind.day => dayTaskColor,
    CustomTaskKind.weekDaily => weekDailyTaskColor,
    CustomTaskKind.weekOnce => weekOnceTaskColor,
  };

  Map<String, dynamic> toJson() => {
    'header': header,
    'panel': panel,
    'dayAction': dayAction,
    'dayAchievement': dayAchievement,
    'weekAction': weekAction,
    'weekAchievement': weekAchievement,
    'dailyTask': dailyTask,
    'dayTask': dayTask,
    'weekDailyTask': weekDailyTask,
    'weekOnceTask': weekOnceTask,
  };

  factory CustomPlanColors.fromJson(Map<String, dynamic> json) =>
      CustomPlanColors(
        header: json['header'] as int? ?? 0xFFE8EAF6,
        panel: json['panel'] as int?,
        dayAction: json['dayAction'] as int? ?? 0xFFF3F6FF,
        dayAchievement: json['dayAchievement'] as int? ?? 0xFFE8F5E9,
        weekAction: json['weekAction'] as int? ?? 0xFFFFF4E0,
        weekAchievement: json['weekAchievement'] as int? ?? 0xFFF3E5F5,
        dailyTask: json['dailyTask'] as int? ?? 0xFF5C6BC0,
        dayTask: json['dayTask'] as int? ?? 0xFF26A69A,
        weekDailyTask: json['weekDailyTask'] as int? ?? 0xFFFF8F00,
        weekOnceTask: json['weekOnceTask'] as int? ?? 0xFFEC407A,
      );
}

class CustomPlanData {
  final int schemaVersion;
  final String deviceId;
  final String updatedAt;
  final List<CustomTask> tasks;
  final List<CustomRecord> records;
  final List<CustomSummary> summaries;
  final CustomPlanColors colors;
  /// key 为 `panel:entityId`，value 为手动排序位置。
  final Map<String, ManualOrder> manualOrders;

  const CustomPlanData({
    required this.schemaVersion,
    required this.deviceId,
    required this.updatedAt,
    required this.tasks,
    required this.records,
    required this.summaries,
    required this.colors,
    this.manualOrders = const {},
  });

  factory CustomPlanData.empty({
    required String deviceId,
    required String now,
  }) => CustomPlanData(
    schemaVersion: 2,
    deviceId: deviceId,
    updatedAt: now,
    tasks: const [],
    records: const [],
    summaries: const [],
    colors: const CustomPlanColors(),
    manualOrders: const {},
  );

  CustomPlanData copyWith({
    String? updatedAt,
    List<CustomTask>? tasks,
    List<CustomRecord>? records,
    List<CustomSummary>? summaries,
    CustomPlanColors? colors,
    Map<String, ManualOrder>? manualOrders,
  }) => CustomPlanData(
    schemaVersion: schemaVersion,
    deviceId: deviceId,
    updatedAt: updatedAt ?? this.updatedAt,
    tasks: tasks ?? this.tasks,
    records: records ?? this.records,
    summaries: summaries ?? this.summaries,
    colors: colors ?? this.colors,
    manualOrders: manualOrders ?? this.manualOrders,
  );

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'deviceId': deviceId,
    'updatedAt': updatedAt,
    'tasks': tasks.map((task) => task.toJson()).toList(),
    'records': records.map((record) => record.toJson()).toList(),
    'summaries': summaries.map((summary) => summary.toJson()).toList(),
    'colors': colors.toJson(),
    'manualOrders':
        manualOrders.map((key, value) => MapEntry(key, value.toJson())),
  };

  factory CustomPlanData.fromJson(Map<String, dynamic> json) {
    final deviceId = json['deviceId'] as String? ?? '';
    final now = DateTime.now().toUtc().toIso8601String();
    final base = CustomPlanData.empty(deviceId: deviceId, now: now);
    return CustomPlanData(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      deviceId: deviceId.isNotEmpty ? deviceId : base.deviceId,
      updatedAt: json['updatedAt'] as String? ?? now,
      tasks: (json['tasks'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(CustomTask.fromJson)
          .toList(),
      records: (json['records'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(CustomRecord.fromJson)
          .toList(),
      summaries: (json['summaries'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(CustomSummary.fromJson)
          .toList(),
      colors: json['colors'] is Map<String, dynamic>
          ? CustomPlanColors.fromJson(json['colors'] as Map<String, dynamic>)
          : const CustomPlanColors(),
      manualOrders: (json['manualOrders'] as Map<String, dynamic>? ?? {})
          .map(
            (key, value) => MapEntry(
              key,
              ManualOrder.fromJson(value as Map<String, dynamic>),
            ),
          ),
    );
  }

  String serialize() => jsonEncode(toJson());

  static CustomPlanData deserialize(String source) {
    final decoded = jsonDecode(source) as Map<String, dynamic>;
    return CustomPlanData.fromJson(decoded);
  }
}

/// 以凌晨 4 点为一天分界、周一凌晨 4 点为一周分界的日期工具。
class CustomPlanTime {
  static const int dayBoundaryHour = 4;

  static DateTime logicalNow([DateTime? now]) =>
      (now ?? DateTime.now()).subtract(const Duration(hours: dayBoundaryHour));

  static String dateKey([DateTime? now]) {
    final value = logicalNow(now);
    return '${value.year.toString().padLeft(4, '0')}-'
        '${value.month.toString().padLeft(2, '0')}-'
        '${value.day.toString().padLeft(2, '0')}';
  }

  static DateTime parseDate(String key) {
    final parts = key.split('-').map((part) => int.parse(part)).toList();
    return DateTime(parts[0], parts[1], parts[2]);
  }

  static String weekKeyForDate(String dateKey) {
    final date = parseDate(dateKey);
    final monday = date.subtract(Duration(days: date.weekday - 1));
    return dateKeyOf(monday);
  }

  static String dateKeyOf(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static List<String> datesOfWeek(String weekKey) {
    final start = parseDate(weekKey);
    return List.generate(
      7,
      (index) => dateKeyOf(start.add(Duration(days: index))),
    );
  }

  static String weekLabel(String weekKey) {
    final start = parseDate(weekKey);
    final end = start.add(const Duration(days: 6));
    return '${dateKeyOf(start)} ~ ${dateKeyOf(end)}';
  }

  /// 某个日期是否已经过了次日 4 点。
  static bool isEnded(String dateKey, [DateTime? now]) =>
      dateKey.compareTo(CustomPlanTime.dateKey(now)) < 0;

  static String shiftDate(String dateKey, int days) =>
      dateKeyOf(parseDate(dateKey).add(Duration(days: days)));

  static String nextWeek(String weekKey) =>
      dateKeyOf(parseDate(weekKey).add(const Duration(days: 7)));
}
