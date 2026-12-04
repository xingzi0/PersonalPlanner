import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/custom_plan.dart';
import '../../domain/custom_plan_sort.dart';
import '../../providers/custom_plan_provider.dart';
import '../widgets/color_picker_dialog.dart';
import '../widgets/note_manager_dialog.dart';
import '../widgets/time_input.dart';
import 'summary_dialog.dart';

/// 把颜色与白色混合，得到色相明显但仍可读的柔和背景。
Color softBackground(Color color) => Color.lerp(color, Colors.white, 0.70)!;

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
                        keyboardType: TextInputType.number,
                        inputFormatters: const [TimeInputFormatter()],
                        decoration: const InputDecoration(
                          labelText: '开始',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: endController,
                        keyboardType: TextInputType.number,
                        inputFormatters: const [TimeInputFormatter()],
                        decoration: const InputDecoration(
                          labelText: '结束',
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
            onPressed: () {
              if (isCompleted) {
                final hasInvalidTime = [startController.text, endController.text]
                    .any((text) =>
                        text.trim().isNotEmpty &&
                        normalizePlanTime(text) == null);
                if (hasInvalidTime) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('请输入有效时间，例如 0900')),
                  );
                  return;
                }
              }
              Navigator.pop(dialogContext, 'confirm');
            },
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
      startTime = normalizePlanTime(startController.text);
      endTime = normalizePlanTime(endController.text);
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

  Future<void> _pickColor({
    required String key,
    required Color current,
    required bool isPanel,
  }) async {
    final picked = await showColorPicker(
      context: context,
      initialColor: current,
      title: '选择颜色',
    );
    if (picked == null) return;
    final notifier = ref.read(customPlanProvider.notifier);
    if (isPanel) {
      await notifier.setPanelColor(key, picked.value);
    } else {
      await notifier.setTaskColor(key, picked.value);
    }
  }

  void _showColorSettings(CustomPlanData data) {
    final entries = <(String, String, Color)>[
      ('今日任务', 'dayTask', data.colors.dayTaskColor),
      ('日常任务', 'dailyTask', data.colors.dailyTaskColor),
      ('本周单次任务', 'weekOnceTask', data.colors.weekOnceTaskColor),
      ('本周持续任务', 'weekDailyTask', data.colors.weekDailyTaskColor),
    ];
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('颜色设置'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '面板颜色',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 2),
              _TaskColorRow(
                label: '面板背景',
                color: data.colors.panelColor,
                onPick: () => _pickColor(
                  key: 'panel',
                  current: data.colors.panelColor,
                  isPanel: true,
                ),
              ),
              const Divider(height: 12),
              const Text(
                '任务颜色',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 2),
              for (final entry in entries)
                _TaskColorRow(
                  label: entry.$1,
                  color: entry.$3,
                  onPick: () => _pickColor(
                    key: entry.$2,
                    current: entry.$3,
                    isPanel: false,
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('关闭'),
          ),
        ],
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
      color: softBackground(data.colors.headerColor),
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
      color: data.colors.panelColor,
      action: _InlineCreate(
        expanded: _expanded.contains('day'),
        onToggle: () => _toggleExpanded('day'),
        label: '创建今日任务',
        onPressed: () => _showCreateDialog(CustomTaskKind.day),
      ),
      child: tasks.isEmpty
          ? const Center(child: Text('没有待处理的日行动'))
          : ReorderableListView.builder(
              buildDefaultDragHandles: false,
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
                final record = _recordFor(data, task.id, _dateKey);
                return _DraggableItem(
                  key: ValueKey(task.id),
                  index: index,
                  child: _taskTile(
                    task: task,
                    color: data.colors.taskColor(task.kind),
                    subtitle: '待处理',
                    notes: record?.notes ?? const [],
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
                      record: record,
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
      color: data.colors.panelColor,
      child: records.isEmpty
          ? const Center(child: Text('今天还没有已完成的任务'))
          : ReorderableListView.builder(
              buildDefaultDragHandles: false,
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
                return _DraggableItem(
                  key: ValueKey(record.id),
                  index: index,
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
      color: data.colors.panelColor,
      action: _WeekInlineCreate(
        expanded: _expanded.contains('week'),
        onToggle: () => _toggleExpanded('week'),
        onDaily: () => _showCreateDialog(CustomTaskKind.weekDaily),
        onOnce: () => _showCreateDialog(CustomTaskKind.weekOnce),
      ),
      child: tasks.isEmpty
          ? const Center(child: Text('这一周还没有周行动'))
          : ReorderableListView.builder(
              buildDefaultDragHandles: false,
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
                return _DraggableItem(
                  key: ValueKey(task.id),
                  index: index,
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
      color: data.colors.panelColor,
      child: entries.isEmpty
          ? const Center(child: Text('本周还没有成就记录'))
          : ReorderableListView.builder(
              buildDefaultDragHandles: false,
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
                  return _DraggableItem(
                    key: ValueKey(entry.id),
                    index: index,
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
                return _DraggableItem(
                  key: ValueKey(entry.id),
                  index: index,
                  child: _StatsRow(
                    label: '${task.kind.label}：${task.title}',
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
      color: softBackground(color),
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
              tooltip: '',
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
        color: softBackground(color),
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

/// 整条任务/成就按住即可拖动，右侧不再显示默认拖动把手。
class _DraggableItem extends StatelessWidget {
  final int index;
  final Widget child;

  const _DraggableItem({
    required super.key,
    required this.index,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => ReorderableDragStartListener(
        index: index,
        child: child,
      );
}

class _TaskColorRow extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onPick;

  const _TaskColorRow({
    required this.label,
    required this.color,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      title: Text(label),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: onPick,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                border: Border.all(color: Colors.black26, width: 1),
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: '打开取色器',
            onPressed: onPick,
            icon: const Icon(Icons.colorize),
          ),
        ],
      ),
    );
  }
}
