import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/custom_plan.dart';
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

  CustomRecord? _recordFor(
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

  CustomRecord? _recordForTaskInWeek(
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

  List<CustomTask> _dayTasks(
    CustomPlanData data,
    String dateKey, {
    bool includeDeleted = false,
  }) {
    final weekKey = CustomPlanTime.weekKeyForDate(dateKey);
    return data.tasks.where((task) => includeDeleted || !task.deleted).where((
      task,
    ) {
      return switch (task.kind) {
        CustomTaskKind.daily => task.createdDate.compareTo(dateKey) <= 0,
        CustomTaskKind.day => task.createdDate == dateKey,
        CustomTaskKind.weekDaily =>
          task.weekStartDate == weekKey &&
              task.createdDate.compareTo(dateKey) <= 0,
        CustomTaskKind.weekOnce => false,
      };
    }).toList()..sort((a, b) => a.kind.index.compareTo(b.kind.index));
  }

  List<CustomTask> _weekTasks(
    CustomPlanData data,
    String weekKey, {
    bool includeDeleted = false,
  }) =>
      data.tasks
          .where((task) => includeDeleted || !task.deleted)
          .where(
            (task) =>
                task.weekStartDate == weekKey &&
                (task.kind == CustomTaskKind.weekOnce ||
                    task.kind == CustomTaskKind.weekDaily),
          )
          .toList()
        ..sort((a, b) => a.kind.index.compareTo(b.kind.index));

  int _outcomeCount(
    CustomPlanData data,
    String weekKey,
    CustomTaskKind kind,
    CustomOutcome outcome,
  ) {
    final dates = CustomPlanTime.datesOfWeek(weekKey);
    var count = 0;
    for (final date in dates) {
      for (final task in _dayTasks(data, date, includeDeleted: true)) {
        if (task.kind != kind) continue;
        final record = _recordFor(data, task.id, date);
        final value = record?.outcome ?? CustomOutcome.pending;
        if (value == outcome) count++;
      }
    }
    return count;
  }

  Future<void> _showCreateDialog(CustomTaskKind kind) async {
    final controller = TextEditingController();
    final dateKey = _dateKey;
    final weekKey = _weekKey;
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
    await ref
        .read(customPlanProvider.notifier)
        .addTask(
          title: controller.text,
          kind: kind,
          dateKey: dateKey,
          weekKey: weekKey,
        );
  }

  Future<void> _showOutcomeDialog(
    CustomTask task,
    String slotDate,
    CustomOutcome outcome,
  ) async {
    final controller = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${outcome.label}：${task.title}'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(hintText: '备注（可留空）'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(outcome.label),
          ),
        ],
      ),
    );
    if (result != true || !mounted) return;
    await ref
        .read(customPlanProvider.notifier)
        .setOutcome(
          taskId: task.id,
          slotDate: slotDate,
          outcome: outcome,
          note: controller.text,
        );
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
                title: '任务颜色',
                entries: [
                  ('日常任务', 'dailyTask', data.colors.dailyTask),
                  ('今日任务', 'dayTask', data.colors.dayTask),
                  ('本周持续任务', 'weekDailyTask', data.colors.weekDailyTask),
                  ('本周单次任务', 'weekOnceTask', data.colors.weekOnceTask),
                ],
                onChanged: (key, color) => ref
                    .read(customPlanProvider.notifier)
                    .setTaskColor(key, color),
              ),
            ],
          ),
        ),
      ),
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
    final colors = data.colors;
    return Container(
      color: colors.headerColor.withOpacity(0.18),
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
          : ListView.builder(
              itemCount: tasks.length,
              itemBuilder: (context, index) {
                final task = tasks[index];
                return _taskTile(
                  task: task,
                  color: data.colors.taskColor(task.kind),
                  subtitle: CustomOutcome.pending.label,
                  notes: const [],
                  onComplete: () => _showOutcomeDialog(
                    task,
                    _dateKey,
                    CustomOutcome.completed,
                  ),
                  onSkip: () =>
                      _showOutcomeDialog(task, _dateKey, CustomOutcome.skipped),
                  onManageNotes: () => _showNoteManager(
                    task,
                    _dateKey,
                    canAddNote: false,
                  ),
                  onDelete: () =>
                      ref.read(customPlanProvider.notifier).deleteTask(task.id),
                );
              },
            ),
    );
  }

  Widget _dayAchievementPanel(CustomPlanData data) {
    final completedIds = data.records
        .where(
          (record) =>
              !record.deleted &&
              record.slotDate == _dateKey &&
              record.outcome == CustomOutcome.completed,
        )
        .map((record) => record.taskId)
        .toSet();
    final tasks = _dayTasks(
      data,
      _dateKey,
      includeDeleted: true,
    ).where((task) => completedIds.contains(task.id)).toList();
    return _panel(
      title: '今日成就',
      color: data.colors.dayAchievementColor,
      child: tasks.isEmpty
          ? const Center(child: Text('今天还没有已完成的任务'))
          : ListView.builder(
              itemCount: tasks.length,
              itemBuilder: (context, index) {
                final task = tasks[index];
                final record = _recordFor(data, task.id, _dateKey);
                return _taskTile(
                  task: task,
                  color: data.colors.taskColor(task.kind),
                  subtitle: '已完成',
                  notes: record?.notes ?? const [],
                  onManageNotes: () => _showNoteManager(
                    task,
                    _dateKey,
                    canAddNote: true,
                  ),
                );
              },
            ),
    );
  }

  Widget _weekActionPanel(CustomPlanData data) {
    final tasks = _weekTasks(data, _weekKey).where((task) {
      if (task.kind == CustomTaskKind.weekDaily) return true;
      final outcome = _recordForTaskInWeek(data, task.id, _weekKey)?.outcome;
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
          : ListView.builder(
              itemCount: tasks.length,
              itemBuilder: (context, index) {
                final task = tasks[index];
                final isOnce = task.kind == CustomTaskKind.weekOnce;
                final onceRecord = isOnce
                    ? _recordForTaskInWeek(data, task.id, _weekKey)
                    : null;
                final onceSlot = onceRecord?.slotDate ??
                    CustomPlanTime.datesOfWeek(_weekKey).first;
                return _taskTile(
                  task: task,
                  color: data.colors.taskColor(task.kind),
                  subtitle: isOnce ? CustomOutcome.pending.label : '仅在日行动栏操作',
                  notes: onceRecord?.notes ?? const [],
                  onComplete: isOnce
                      ? () => _showOutcomeDialog(
                          task,
                          _dateKey,
                          CustomOutcome.completed,
                        )
                      : null,
                  onSkip: isOnce
                      ? () => _showOutcomeDialog(
                          task,
                          _dateKey,
                          CustomOutcome.skipped,
                        )
                      : null,
                  onManageNotes: isOnce
                      ? () => _showNoteManager(
                          task,
                          onceSlot,
                          canAddNote: true,
                        )
                      : null,
                  onDelete: () =>
                      ref.read(customPlanProvider.notifier).deleteTask(task.id),
                );
              },
            ),
    );
  }

  Widget _weekAchievementPanel(CustomPlanData data) {
    final completedWeekTasks = _weekTasks(data, _weekKey, includeDeleted: true)
        .where((task) {
          return task.kind == CustomTaskKind.weekOnce &&
              _recordForTaskInWeek(data, task.id, _weekKey)?.outcome ==
                  CustomOutcome.completed;
        })
        .toList();
    return _panel(
      title: '本周成就',
      color: data.colors.weekAchievementColor,
      child: ListView(
        children: [
          _StatsRow(
            label: '日常任务',
            completed: _outcomeCount(
              data,
              _weekKey,
              CustomTaskKind.daily,
              CustomOutcome.completed,
            ),
            skipped: _outcomeCount(
              data,
              _weekKey,
              CustomTaskKind.daily,
              CustomOutcome.skipped,
            ),
            pending: _outcomeCount(
              data,
              _weekKey,
              CustomTaskKind.daily,
              CustomOutcome.pending,
            ),
          ),
          _StatsRow(
            label: '本周持续任务',
            completed: _outcomeCount(
              data,
              _weekKey,
              CustomTaskKind.weekDaily,
              CustomOutcome.completed,
            ),
            skipped: _outcomeCount(
              data,
              _weekKey,
              CustomTaskKind.weekDaily,
              CustomOutcome.skipped,
            ),
            pending: _outcomeCount(
              data,
              _weekKey,
              CustomTaskKind.weekDaily,
              CustomOutcome.pending,
            ),
          ),
          const Divider(),
          if (completedWeekTasks.isEmpty)
            const ListTile(title: Text('本周还没有已完成的一次性任务'))
          else
            for (final task in completedWeekTasks)
              _taskTile(
                task: task,
                color: data.colors.taskColor(task.kind),
                subtitle: '已完成',
                notes:
                    _recordForTaskInWeek(data, task.id, _weekKey)?.notes ??
                    const [],
                onManageNotes: () => _showNoteManager(
                  task,
                  _recordForTaskInWeek(data, task.id, _weekKey)?.slotDate ??
                      CustomPlanTime.datesOfWeek(_weekKey).first,
                  canAddNote: true,
                ),
              ),
        ],
      ),
    );
  }

  Widget _taskTile({
    required CustomTask task,
    required Color color,
    required String subtitle,
    required List<CustomNote> notes,
    VoidCallback? onComplete,
    VoidCallback? onSkip,
    VoidCallback? onManageNotes,
    VoidCallback? onDelete,
  }) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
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
              onDelete != null)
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
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _showNoteManager(
    CustomTask task,
    String slotDate, {
    required bool canAddNote,
  }) async {
    final data = ref.read(customPlanProvider).value;
    final record = data == null ? null : _recordFor(data, task.id, slotDate);
    await showDialog<void>(
      context: context,
      builder: (_) => NoteManagerDialog(
        taskId: task.id,
        slotDate: slotDate,
        taskTitle: task.title,
        notes: record?.notes ?? const [],
        canAddNote: canAddNote,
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
        FilledButton.tonal(onPressed: onDaily, child: const Text('创建本周持续任务')),
        const SizedBox(width: 6),
        FilledButton.tonal(onPressed: onOnce, child: const Text('创建本周单次任务')),
        IconButton(icon: const Icon(Icons.close), onPressed: onToggle),
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  final String label;
  final int completed;
  final int skipped;
  final int pending;

  const _StatsRow({
    required this.label,
    required this.completed,
    required this.skipped,
    required this.pending,
  });

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    title: Text(label),
    subtitle: Text('完成 $completed · 跳过 $skipped · 未完成 $pending'),
  );
}

class _ColorSection extends StatelessWidget {
  final String title;
  final List<(String, String, int)> entries;
  final void Function(String key, int color) onChanged;

  const _ColorSection({
    required this.title,
    required this.entries,
    required this.onChanged,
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
            width: 220,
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
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
