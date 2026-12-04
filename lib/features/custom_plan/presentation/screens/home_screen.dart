import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/custom_plan.dart';
import '../../domain/custom_plan_sort.dart';
import '../../providers/custom_plan_provider.dart';
import '../widgets/note_manager_dialog.dart';
import 'summary_dialog.dart';

const _presetColors = <int>[
  0xFFE8EAF6,
  0xFFF3F6FF,
  0xFFE8F5E9,
  0xFFFFF4E0,
  0xFFF3E5F5,
  0xFF5C6BC0,
  0xFF26A69A,
  0xFFFF8F00,
  0xFFEC407A,
  0xFF37474F,
  0xFFFFFFFF,
];

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late String _dateKey;
  late String _weekKey;
  final Set<String> _expanded = <String>{};

  @override
  void initState() {
    super.initState();
    _dateKey = CustomPlanTime.dateKey();
    _weekKey = CustomPlanTime.weekKeyForDate(_dateKey);
  }

  void _toggleExpanded(String key) {
    setState(() {
      if (_expanded.contains(key)) {
        _expanded.remove(key);
      } else {
        _expanded.clear();
        _expanded.add(key);
      }
    });
  }

  CustomRecord? _recordFor(CustomPlanData data, String taskId, String slotDate) =>
      CustomPlanSort.recordFor(data, taskId, slotDate);

  CustomRecord? _recordInWeek(
    CustomPlanData data,
    String taskId,
    String weekKey,
  ) =>
      CustomPlanSort.recordInWeek(data, taskId, weekKey);

  List<CustomTask> _dayTasks(
    CustomPlanData data,
    String dateKey, {
    bool includeDeleted = false,
  }) =>
      CustomPlanSort.dayTasks(data, dateKey, includeDeleted: includeDeleted);

  List<CustomTask> _weekTasks(
    CustomPlanData data,
    String weekKey, {
    bool includeDeleted = false,
  }) =>
      CustomPlanSort.weekTasks(data, weekKey, includeDeleted: includeDeleted);

  CustomTask? _taskById(CustomPlanData data, String taskId) {
    for (final task in data.tasks) {
      if (task.id == taskId) return task;
    }
    return null;
  }

  String? _normalizeTime(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(trimmed);
    if (match == null) return null;
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour > 23 || minute > 59) return null;
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  Future<void> _showCreateDialog(CustomTaskKind kind) async {
    final controller = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('创建${kind.label}'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(hintText: '输入任务名称'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('创建'),
          ),
        ],
      ),
    );
    if (result != true || !mounted) return;
    await ref.read(customPlanProvider.notifier).addTask(
          title: controller.text,
          kind: kind,
          dateKey: _dateKey,
          weekKey: _weekKey,
        );
  }

  Future<void> _showOutcomeDialog(
    CustomTask task,
    String slotDate,
    CustomOutcome outcome,
  ) async {
    final controller = TextEditingController();
    final startController = TextEditingController();
    final endController = TextEditingController();
    final isCompleted = outcome == CustomOutcome.completed;
    final isSkipped = outcome == CustomOutcome.skipped;
    final canPostpone = isSkipped &&
        (task.kind == CustomTaskKind.day ||
            task.kind == CustomTaskKind.weekOnce);
    final postponeLabel = task.kind == CustomTaskKind.weekOnce
        ? '顺延至下周'
        : '顺延至明日';

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${outcome.label}：${task.title}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isCompleted) ...[
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: startController,
                        decoration: const InputDecoration(
                          labelText: '开始 HH:mm',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: endController,
                        decoration: const InputDecoration(
                          labelText: '结束 HH:mm',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: controller,
                autofocus: !isCompleted,
                maxLines: 3,
                decoration: const InputDecoration(hintText: '备注（可留空）'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'cancel'),
            child: const Text('取消'),
          ),
          if (canPostpone)
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'postpone'),
              child: Text(postponeLabel),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, 'confirm'),
            child: Text(outcome.label),
          ),
        ],
      ),
    );
    if (result == null || result == 'cancel' || !mounted) return;
    final notifier = ref.read(customPlanProvider.notifier);
    if (result == 'postpone') {
      await notifier.postponeTask(
        taskId: task.id,
        slotDate: slotDate,
        autoNoteText: postponeLabel,
      );
      return;
    }
    String? startTime;
    String? endTime;
    if (isCompleted) {
      startTime = _normalizeTime(startController.text);
      endTime = _normalizeTime(endController.text);
      if (startController.text.trim().isNotEmpty && startTime == null) return;
      if (endController.text.trim().isNotEmpty && endTime == null) return;
    }
    await notifier.setOutcome(
      taskId: task.id,
      slotDate: slotDate,
      outcome: outcome,
      note: controller.text,
      startTime: startTime,
      endTime: endTime,
    );
  }

  Future<void> _showNoteManager(
    CustomTask task,
    String slotDate, {
    required bool canAddNote,
    bool canEditTime = false,
    CustomRecord? record,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (_) => NoteManagerDialog(
        taskId: task.id,
        slotDate: slotDate,
        taskTitle: task.title,
        notes: record?.notes ?? const [],
        canAddNote: canAddNote,
        canEditTime: canEditTime,
        startTime: record?.startTime,
        endTime: record?.endTime,
      ),
    );
  }

  Future<void> _showTaskNoteManager(CustomTask task) async {
    await showDialog<void>(
      context: context,
      builder: (_) => NoteManagerDialog(
        taskId: task.id,
        slotDate: _dateKey,
        taskTitle: task.title,
        notes: task.weekNotes,
        canAddNote: true,
        weekTaskId: task.id,
      ),
    );
  }

  Future<void> _showCustomColorDialog(String key, int current) async {
    final controller = TextEditingController(
      text: '#${current.toRadixString(16).padLeft(8, '0').toUpperCase()}',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('自定义颜色'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '颜色值，如 #FF5C6BC0',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (saved != true) return;
    var text = controller.text.trim().replaceFirst('#', '');
    if (text.length == 6) text = 'FF$text';
    if (text.length != 8) return;
    final value = int.tryParse(text, radix: 16);
    if (value == null) return;
    await ref.read(customPlanProvider.notifier).setTaskColor(key, value);
  }

  void _showColorSettings(CustomPlanData data) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('颜色设置', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              _ColorSection(
                title: '面板颜色',
                entries: [
                  ('顶栏', 'header', data.colors.header),
                  ('日行动面板', 'dayAction', data.colors.dayAction),
                  ('今日成就面板', 'dayAchievement', data.colors.dayAchievement),
                  ('周行动面板', 'weekAction', data.colors.weekAction),
                  ('本周成就面板', 'weekAchievement', data.colors.weekAchievement),
                ],
                onChanged: (key, color) => ref
                    .read(customPlanProvider.notifier)
                    .setPanelColor(key, color),
              ),
              const SizedBox(height: 12),
              _ColorSection(
                title: '任务颜色（同时用于对应成就）',
                entries: [
                  ('日常任务', 'dailyTask', data.colors.dailyTask),
                  ('今日任务', 'dayTask', data.colors.dayTask),
                  ('本周持续任务', 'weekDailyTask', data.colors.weekDailyTask),
                  ('本周单次任务', 'weekOnceTask', data.colors.weekOnceTask),
                ],
                allowCustom: true,
                onChanged: (key, color) => ref
                    .read(customPlanProvider.notifier)
                    .setTaskColor(key, color),
                onCustom: _showCustomColorDialog,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _onReorder<T>({
    required String panel,
    required List<T> items,
    required int oldIndex,
    required int newIndex,
    required String Function(T item) id,
    required String Function(T item) kind,
  }) {
    var target = newIndex;
    if (target > oldIndex) target -= 1;
    if (target == oldIndex || target < 0 || target >= items.length) return;
    final dragged = items[oldIndex];
    final crossType = kind(dragged) != kind(items[target]);
    final isWeekTask = kind(dragged) == CustomTaskKind.weekOnce.wireName ||
        kind(dragged) == CustomTaskKind.weekDaily.wireName ||
        kind(dragged) == 'weekAchievement';
    final dateKey = _dateKey;
    final weekKey = crossType || isWeekTask ? _weekKey : '*';
    ref.read(customPlanProvider.notifier).setManualOrder(
          panel: panel,
          entityId: id(dragged),
          rank: target,
          crossType: crossType,
          dateKey: dateKey,
          weekKey: weekKey,
        );
  }

  @override
  Widget build(BuildContext context) {
    final asyncData = ref.watch(customPlanProvider);
    return Scaffold(
      body: asyncData.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('加载失败：$error')),
        data: (data) => Theme(
          data: ThemeData(
            brightness: Brightness.light,
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
          ),
          child: _buildHome(data),
        ),
      ),
    );
  }

  Widget _buildHome(CustomPlanData data) {
    return Container(
      color: data.colors.headerColor.withOpacity(0.18),
      child: Column(
        children: [
          _buildTopBar(data),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= 900) {
                    return Column(
                      children: [
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: _dayActionPanel(data)),
                              const SizedBox(width: 12),
                              Expanded(child: _dayAchievementPanel(data)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: _weekActionPanel(data)),
                              const SizedBox(width: 12),
                              Expanded(child: _weekAchievementPanel(data)),
                            ],
                          ),
                        ),
                      ],
                    );
                  }
                  return SingleChildScrollView(
                    child: Column(
                      children: [
                        SizedBox(height: 360, child: _dayActionPanel(data)),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 280,
                          child: _dayAchievementPanel(data),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(height: 360, child: _weekActionPanel(data)),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 320,
                          child: _weekAchievementPanel(data),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(CustomPlanData data) {
    return Container(
      color: data.colors.headerColor,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          _InlineCreate(
            expanded: _expanded.contains('top'),
            onToggle: () => _toggleExpanded('top'),
            label: '创建日常任务',
            onPressed: () => _showCreateDialog(CustomTaskKind.daily),
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: () => _openSummary(0),
            icon: const Icon(Icons.calendar_month_outlined),
            label: Text(_dateKey),
          ),
          TextButton.icon(
            onPressed: () => _openSummary(1),
            icon: const Icon(Icons.date_range_outlined),
            label: Text('第 ${_weekIndexOf(_weekKey)} 周'),
          ),
          IconButton(
            tooltip: '颜色设置',
            onPressed: () => _showColorSettings(data),
            icon: const Icon(Icons.palette_outlined),
          ),
        ],
      ),
    );
  }

  Future<void> _openSummary(int tab) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => SummaryDialog(
        initialTab: tab,
        initialDate: _dateKey,
        initialWeek: _weekKey,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (tab == 0) {
        _dateKey = result;
        _weekKey = CustomPlanTime.weekKeyForDate(result);
      } else {
        _weekKey = result;
        _dateKey = CustomPlanTime.datesOfWeek(result).first;
      }
    });
  }

  int _weekIndexOf(String weekKey) {
    final start = CustomPlanTime.parseDate(weekKey);
    final first = DateTime(start.year, 1, 1);
    final days = start.difference(first).inDays;
    return (days / 7).floor() + 1;
  }

  Widget _panel({
    required String title,
    required Color color,
    required Widget child,
    Widget? action,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ?action,
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          const Divider(height: 1),
          Expanded(child: child),
        ],
      ),
    );
  }

  Widget _dayActionPanel(CustomPlanData data) {
    final tasks = _dayTasks(data, _dateKey).where((task) {
      final outcome = _recordFor(data, task.id, _dateKey)?.outcome;
      return outcome == null || outcome == CustomOutcome.pending;
    }).toList();
    return _panel(
      title: '日行动',
      color: data.colors.dayActionColor,
      action: _InlineCreate(
        expanded: _expanded.contains('day'),
        onToggle: () => _toggleExpanded('day'),
        label: '创建今日任务',
        onPressed: () => _showCreateDialog(CustomTaskKind.day),
      ),
      child: tasks.isEmpty
          ? const Center(child: Text('没有待处理的日行动'))
          : ReorderableListView.builder(
              itemCount: tasks.length,
              onReorder: (oldIndex, newIndex) => _onReorder(
                panel: CustomPlanSort.dayAction,
                items: tasks,
                oldIndex: oldIndex,
                newIndex: newIndex,
                id: (task) => task.id,
                kind: (task) => task.kind.wireName,
              ),
              itemBuilder: (context, index) {
                final task = tasks[index];
                return KeyedSubtree(
                  key: ValueKey(task.id),
                  child: _taskTile(
                    task: task,
                    color: data.colors.taskColor(task.kind),
                    subtitle: '待处理',
                    notes: const [],
                    onComplete: () => _showOutcomeDialog(
                      task,
                      _dateKey,
                      CustomOutcome.completed,
                    ),
                    onSkip: () => _showOutcomeDialog(
                      task,
                      _dateKey,
                      CustomOutcome.skipped,
                    ),
                    onManageNotes: () => _showNoteManager(
                      task,
                      _dateKey,
                      canAddNote: true,
                    ),
                    onDelete: () =>
                        ref.read(customPlanProvider.notifier).deleteTask(task.id),
                  ),
                );
              },
            ),
    );
  }

  Widget _dayAchievementPanel(CustomPlanData data) {
    final records = CustomPlanSort.dayRecords(
      data,
      _dateKey,
      CustomOutcome.completed,
    );
    return _panel(
      title: '今日成就',
      color: data.colors.dayAchievementColor,
      child: records.isEmpty
          ? const Center(child: Text('今天还没有已完成的任务'))
          : ReorderableListView.builder(
              itemCount: records.length,
              onReorder: (oldIndex, newIndex) => _onReorder(
                panel: CustomPlanSort.dayAchievement,
                items: records,
                oldIndex: oldIndex,
                newIndex: newIndex,
                id: (record) => record.id,
                kind: (record) =>
                    _taskById(data, record.taskId)?.kind.wireName ?? 'day',
              ),
              itemBuilder: (context, index) {
                final record = records[index];
                final task = _taskById(data, record.taskId);
                if (task == null) return const SizedBox.shrink();
                final timeLabel = record.startTime == null
                    ? null
                    : '${record.startTime}--${record.endTime ?? ''}';
                return KeyedSubtree(
                  key: ValueKey(record.id),
                  child: _taskTile(
                    task: task,
                    color: data.colors.taskColor(task.kind),
                    subtitle: '已完成',
                    timeLabel: timeLabel,
                    notes: record.notes,
                    onManageNotes: () => _showNoteManager(
                      task,
                      _dateKey,
                      canAddNote: true,
                      canEditTime: true,
                      record: record,
                    ),
                    onDeleteRecord: () => ref
                        .read(customPlanProvider.notifier)
                        .deleteRecord(record.id),
                  ),
                );
              },
            ),
    );
  }

  Widget _weekActionPanel(CustomPlanData data) {
    final tasks = _weekTasks(data, _weekKey).where((task) {
      if (task.kind == CustomTaskKind.weekDaily) return true;
      final outcome = _recordInWeek(data, task.id, _weekKey)?.outcome;
      return outcome == null || outcome == CustomOutcome.pending;
    }).toList();
    return _panel(
      title: '周行动',
      color: data.colors.weekActionColor,
      action: _WeekInlineCreate(
        expanded: _expanded.contains('week'),
        onToggle: () => _toggleExpanded('week'),
        onDaily: () => _showCreateDialog(CustomTaskKind.weekDaily),
        onOnce: () => _showCreateDialog(CustomTaskKind.weekOnce),
      ),
      child: tasks.isEmpty
          ? const Center(child: Text('这一周还没有周行动'))
          : ReorderableListView.builder(
              itemCount: tasks.length,
              onReorder: (oldIndex, newIndex) => _onReorder(
                panel: CustomPlanSort.weekAction,
                items: tasks,
                oldIndex: oldIndex,
                newIndex: newIndex,
                id: (task) => task.id,
                kind: (task) => task.kind.wireName,
              ),
              itemBuilder: (context, index) {
                final task = tasks[index];
                final isOnce = task.kind == CustomTaskKind.weekOnce;
                final onceRecord = isOnce
                    ? _recordInWeek(data, task.id, _weekKey)
                    : null;
                final onceSlot = onceRecord?.slotDate ??
                    CustomPlanTime.datesOfWeek(_weekKey).first;
                return KeyedSubtree(
                  key: ValueKey(task.id),
                  child: _taskTile(
                    task: task,
                    color: data.colors.taskColor(task.kind),
                    subtitle: isOnce ? '待处理' : '',
                    notes: isOnce ? onceRecord?.notes ?? const [] : task.weekNotes,
                    onComplete: isOnce
                        ? () => _showOutcomeDialog(
                              task,
                              onceSlot,
                              CustomOutcome.completed,
                            )
                        : null,
                    onSkip: isOnce
                        ? () => _showOutcomeDialog(
                              task,
                              onceSlot,
                              CustomOutcome.skipped,
                            )
                        : null,
                    onManageNotes: isOnce
                        ? () => _showNoteManager(
                              task,
                              onceSlot,
                              canAddNote: true,
                              record: onceRecord,
                            )
                        : () => _showTaskNoteManager(task),
                    onDelete: () =>
                        ref.read(customPlanProvider.notifier).deleteTask(task.id),
                  ),
                );
              },
            ),
    );
  }

  List<WeekAchievementEntry> _weekAchievementEntries(CustomPlanData data) {
    final entries = <WeekAchievementEntry>[];
    final orderedWeekTasks = _weekTasks(data, _weekKey, includeDeleted: true);
    for (final task in orderedWeekTasks) {
      if (task.kind != CustomTaskKind.weekOnce) continue;
      final record = _recordInWeek(data, task.id, _weekKey);
      if (record != null && record.outcome == CustomOutcome.completed) {
        entries.add(WeekAchievementEntry.record(record));
      }
    }
    for (final kind in [
      CustomTaskKind.weekDaily,
      CustomTaskKind.daily,
    ]) {
      for (final task in CustomPlanSort.statsTasks(data, _weekKey, kind)) {
        final stats = CustomPlanSort.statsForTask(data, task, _weekKey);
        if (stats.total > 0) entries.add(WeekAchievementEntry.stats(task));
      }
    }
    return entries;
  }

  Widget _weekAchievementPanel(CustomPlanData data) {
    final entries = _weekAchievementEntries(data);
    return _panel(
      title: '本周成就',
      color: data.colors.weekAchievementColor,
      child: entries.isEmpty
          ? const Center(child: Text('本周还没有成就记录'))
          : ReorderableListView.builder(
              itemCount: entries.length,
              onReorder: (oldIndex, newIndex) => _onReorder(
                panel: CustomPlanSort.weekAchievement,
                items: entries,
                oldIndex: oldIndex,
                newIndex: newIndex,
                id: (entry) => entry.id,
                kind: (entry) => entry.record != null
                    ? (_taskById(data, entry.record!.taskId)?.kind.wireName ??
                        'weekOnce')
                    : 'stats',
              ),
              itemBuilder: (context, index) {
                final entry = entries[index];
                if (entry.record != null) {
                  final record = entry.record!;
                  final task = _taskById(data, record.taskId);
                  if (task == null) return const SizedBox.shrink();
                  final timeLabel = record.startTime == null
                      ? null
                      : '${record.startTime}--${record.endTime ?? ''}';
                  return KeyedSubtree(
                    key: ValueKey(entry.id),
                    child: _taskTile(
                      task: task,
                      color: data.colors.taskColor(task.kind),
                      subtitle: '已完成',
                      timeLabel: timeLabel,
                      notes: record.notes,
                      onManageNotes: () => _showNoteManager(
                        task,
                        record.slotDate,
                        canAddNote: true,
                        canEditTime: true,
                        record: record,
                      ),
                      onDeleteRecord: () => ref
                          .read(customPlanProvider.notifier)
                          .deleteRecord(record.id),
                    ),
                  );
                }
                final task = entry.statsTask!;
                final stats = CustomPlanSort.statsForTask(data, task, _weekKey);
                return KeyedSubtree(
                  key: ValueKey(entry.id),
                  child: _StatsRow(
                    label: '${task.kind.label}："${task.title}"',
                    color: data.colors.taskColor(task.kind),
                    completed: stats.completed,
                    skipped: stats.skipped,
                    pending: stats.pending,
                    total: stats.total,
                  ),
                );
              },
            ),
    );
  }

  Widget _taskTile({
    required CustomTask task,
    required Color color,
    required String subtitle,
    required List<CustomNote> notes,
    String? timeLabel,
    VoidCallback? onComplete,
    VoidCallback? onSkip,
    VoidCallback? onManageNotes,
    VoidCallback? onDelete,
    VoidCallback? onDeleteRecord,
  }) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: color.withOpacity(0.16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(width: 6, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(task.title),
                  if (timeLabel != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      timeLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                  for (final note in notes) ...[
                    const SizedBox(height: 2),
                    Text(
                      '· ${note.body}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (onComplete != null ||
              onSkip != null ||
              onManageNotes != null ||
              onDelete != null ||
              onDeleteRecord != null)
            PopupMenuButton<String>(
              onSelected: (value) {
                switch (value) {
                  case 'complete':
                    onComplete?.call();
                    break;
                  case 'skip':
                    onSkip?.call();
                    break;
                  case 'notes':
                    onManageNotes?.call();
                    break;
                  case 'delete':
                    onDelete?.call();
                    break;
                  case 'deleteRecord':
                    onDeleteRecord?.call();
                    break;
                }
              },
              itemBuilder: (context) => [
                if (onComplete != null)
                  const PopupMenuItem(value: 'complete', child: Text('完成')),
                if (onSkip != null)
                  const PopupMenuItem(value: 'skip', child: Text('跳过')),
                if (onManageNotes != null)
                  const PopupMenuItem(value: 'notes', child: Text('管理备注')),
                if (onDelete != null)
                  const PopupMenuItem(value: 'delete', child: Text('删除任务')),
                if (onDeleteRecord != null)
                  const PopupMenuItem(
                    value: 'deleteRecord',
                    child: Text('删除记录'),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _InlineCreate extends StatelessWidget {
  final bool expanded;
  final VoidCallback onToggle;
  final String label;
  final VoidCallback onPressed;

  const _InlineCreate({
    required this.expanded,
    required this.onToggle,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    if (!expanded) {
      return IconButton(
        tooltip: '创建',
        onPressed: onToggle,
        icon: const Icon(Icons.add),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton.tonal(onPressed: onPressed, child: Text(label)),
        IconButton(icon: const Icon(Icons.close), onPressed: onToggle),
      ],
    );
  }
}

class _WeekInlineCreate extends StatelessWidget {
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onDaily;
  final VoidCallback onOnce;

  const _WeekInlineCreate({
    required this.expanded,
    required this.onToggle,
    required this.onDaily,
    required this.onOnce,
  });

  @override
  Widget build(BuildContext context) {
    if (!expanded) {
      return IconButton(
        tooltip: '创建周任务',
        onPressed: onToggle,
        icon: const Icon(Icons.add),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton.tonal(
          onPressed: onDaily,
          child: const Text('创建本周持续任务'),
        ),
        const SizedBox(width: 6),
        FilledButton.tonal(
          onPressed: onOnce,
          child: const Text('创建本周单次任务'),
        ),
        IconButton(icon: const Icon(Icons.close), onPressed: onToggle),
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  final String label;
  final Color color;
  final int completed;
  final int skipped;
  final int pending;
  final int total;

  const _StatsRow({
    required this.label,
    required this.color,
    required this.completed,
    required this.skipped,
    required this.pending,
    required this.total,
  });

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        color: color.withOpacity(0.16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              Container(width: 6, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label),
                    Text(
                      '已完成：$completed/$total · 跳过：$skipped/$total · 未完成：$pending/$total',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

class _ColorSection extends StatelessWidget {
  final String title;
  final List<(String, String, int)> entries;
  final void Function(String key, int color) onChanged;
  final bool allowCustom;
  final Future<void> Function(String key, int color)? onCustom;

  const _ColorSection({
    required this.title,
    required this.entries,
    required this.onChanged,
    this.allowCustom = false,
    this.onCustom,
  });

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      title: Text(title),
      initiallyExpanded: true,
      children: entries.map((entry) {
        return ListTile(
          dense: true,
          title: Text(entry.$1),
          trailing: SizedBox(
            width: 260,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final color in _presetColors)
                  InkWell(
                    onTap: () => onChanged(entry.$2, color),
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: Color(color),
                        border: Border.all(
                          color: color == entry.$3 ? Colors.black : Colors.grey,
                          width: color == entry.$3 ? 3 : 1,
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                if (allowCustom && onCustom != null)
                  InkWell(
                    onTap: () => onCustom!(entry.$2, entry.$3),
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(Icons.colorize, size: 16),
                    ),
                  ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
