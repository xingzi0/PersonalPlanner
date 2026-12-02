import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/custom_plan.dart';
import '../../providers/custom_plan_provider.dart';
import '../widgets/note_manager_dialog.dart';

class SummaryDialog extends ConsumerStatefulWidget {
  final int initialTab;
  final String initialDate;
  final String initialWeek;

  const SummaryDialog({
    super.key,
    required this.initialTab,
    required this.initialDate,
    required this.initialWeek,
  });

  @override
  ConsumerState<SummaryDialog> createState() => _SummaryDialogState();
}

class _SummaryDialogState extends ConsumerState<SummaryDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late DateTime _month;
  late String _detailDate;
  late String _detailWeek;
  late String _summaryKey;
  final TextEditingController _noteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab,
    );
    final initial = CustomPlanTime.parseDate(widget.initialDate);
    _month = DateTime(initial.year, initial.month, 1);
    _detailDate = '';
    _detailWeek = '';
    _summaryKey = '';
  }

  @override
  void dispose() {
    _tabController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _changeMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta, 1);
    });
  }

  List<String> _weeksInMonth() {
    final first = _month;
    final last = DateTime(_month.year, _month.month + 1, 0);
    var cursor = first.subtract(Duration(days: first.weekday - 1));
    final weeks = <String>[];
    while (!cursor.isAfter(last)) {
      weeks.add(CustomPlanTime.dateKeyOf(cursor));
      cursor = cursor.add(const Duration(days: 7));
    }
    return weeks;
  }

  void _openDayDetail(String dateKey) {
    final data = ref.read(customPlanProvider).value;
    final key = 'day:$dateKey';
    setState(() {
      _detailDate = dateKey;
      _detailWeek = '';
      _summaryKey = key;
      _noteController.text =
          data?.summaries.where((item) => item.key == key).firstOrNull?.text ??
          '';
    });
  }

  void _openWeekDetail(String weekKey) {
    final data = ref.read(customPlanProvider).value;
    final key = 'week:$weekKey';
    setState(() {
      _detailWeek = weekKey;
      _detailDate = '';
      _summaryKey = key;
      _noteController.text =
          data?.summaries.where((item) => item.key == key).firstOrNull?.text ??
          '';
    });
  }

  /// 按周翻阅：在周详情里前后跳一周。
  void _changeWeek(int delta) {
    final next = CustomPlanTime.dateKeyOf(
      CustomPlanTime.parseDate(_detailWeek).add(Duration(days: 7 * delta)),
    );
    _openWeekDetail(next);
  }

  /// 按日翻阅：在日详情里前后跳一天。
  void _changeDay(int delta) {
    final next = CustomPlanTime.dateKeyOf(
      CustomPlanTime.parseDate(_detailDate).add(Duration(days: delta)),
    );
    _openDayDetail(next);
  }

  List<CustomTask> _dayTasks(CustomPlanData data, String dateKey) {
    final weekKey = CustomPlanTime.weekKeyForDate(dateKey);
    return data.tasks.where((task) {
      return switch (task.kind) {
        CustomTaskKind.daily => task.createdDate.compareTo(dateKey) <= 0,
        CustomTaskKind.day => task.createdDate == dateKey,
        CustomTaskKind.weekDaily =>
          task.weekStartDate == weekKey &&
              task.createdDate.compareTo(dateKey) <= 0,
        CustomTaskKind.weekOnce => false,
      };
    }).toList();
  }

  List<CustomTask> _weekTasks(CustomPlanData data, String weekKey) {
    return data.tasks
        .where(
          (task) =>
              task.weekStartDate == weekKey &&
              (task.kind == CustomTaskKind.weekOnce ||
                  task.kind == CustomTaskKind.weekDaily),
        )
        .toList();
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

  Future<void> _saveSummary() async {
    if (_summaryKey.isEmpty) return;
    await ref
        .read(customPlanProvider.notifier)
        .saveSummary(key: _summaryKey, text: _noteController.text);
  }

  Future<void> _deleteSummary() async {
    if (_summaryKey.isEmpty) return;
    _noteController.clear();
    await ref.read(customPlanProvider.notifier).deleteSummary(_summaryKey);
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
    if (result != true) return;
    await ref
        .read(customPlanProvider.notifier)
        .setOutcome(
          taskId: task.id,
          slotDate: slotDate,
          outcome: outcome,
          note: controller.text,
        );
  }

  Widget _taskActions(
    CustomTask task,
    String slotDate, {
    required bool canAddNote,
  }) {
    return PopupMenuButton<String>(
      tooltip: '补操作',
      onSelected: (value) {
        switch (value) {
          case 'complete':
            _showOutcomeDialog(task, slotDate, CustomOutcome.completed);
            break;
          case 'skip':
            _showOutcomeDialog(task, slotDate, CustomOutcome.skipped);
            break;
          case 'notes':
            _showNoteManager(task, slotDate, canAddNote: canAddNote);
            break;
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(value: 'complete', child: Text('标记完成')),
        const PopupMenuItem(value: 'skip', child: Text('标记跳过')),
        const PopupMenuItem(value: 'notes', child: Text('管理备注')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final asyncData = ref.watch(customPlanProvider);
    return Dialog(
      child: SizedBox(
        width: 760,
        height: 600,
        child: asyncData.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(child: Text('加载失败：$error')),
          data: (data) => Scaffold(
            appBar: AppBar(
              automaticallyImplyLeading: false,
              title: const Text('记录总结'),
              bottom: TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(text: '日历'),
                  Tab(text: '周历'),
                ],
              ),
              actions: [
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            body: TabBarView(
              controller: _tabController,
              children: [_buildCalendarTab(data), _buildWeekTab(data)],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCalendarTab(CustomPlanData data) {
    if (_detailDate.isNotEmpty) {
      return _buildDayDetail(data, _detailDate);
    }
    final firstWeekday = (_month.weekday - 1) % 7;
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    return Column(
      children: [
        _monthHeader(),
        Row(
          children: [
            for (final label in ['一', '二', '三', '四', '五', '六', '日'])
              Expanded(child: Center(child: Text(label))),
          ],
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(8),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              childAspectRatio: 1,
            ),
            itemCount: firstWeekday + days,
            itemBuilder: (context, index) {
              if (index < firstWeekday) return const SizedBox();
              final day = index - firstWeekday + 1;
              final dateKey = CustomPlanTime.dateKeyOf(
                DateTime(_month.year, _month.month, day),
              );
              final hasRecords = data.records.any(
                (record) => !record.deleted && record.slotDate == dateKey,
              );
              return OutlinedButton(
                onPressed: () => _openDayDetail(dateKey),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Text('$day'),
                    if (hasRecords)
                      const Positioned(
                        bottom: 4,
                        child: CircleAvatar(
                          radius: 2,
                          backgroundColor: Colors.blue,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildWeekTab(CustomPlanData data) {
    if (_detailWeek.isNotEmpty) {
      return _buildWeekDetail(data, _detailWeek);
    }
    return Column(
      children: [
        _monthHeader(),
        Expanded(
          child: ListView(
            children: [
              for (final week in _weeksInMonth())
                ListTile(
                  title: Text(CustomPlanTime.weekLabel(week)),
                  subtitle: Text('第 ${_weekIndexOf(week)} 周'),
                  onTap: () => _openWeekDetail(week),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _monthHeader() => Row(
    children: [
      IconButton(
        onPressed: () => _changeMonth(-1),
        icon: const Icon(Icons.chevron_left),
      ),
      Text(
        '${_month.year}年${_month.month}月',
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      IconButton(
        onPressed: () => _changeMonth(1),
        icon: const Icon(Icons.chevron_right),
      ),
    ],
  );

  int _weekIndexOf(String weekKey) {
    final start = CustomPlanTime.parseDate(weekKey);
    final first = DateTime(start.year, 1, 1);
    return (start.difference(first).inDays / 7).floor() + 1;
  }

  Widget _buildDayDetail(CustomPlanData data, String dateKey) {
    final tasks = _dayTasks(data, dateKey);
    final canAddNote = dateKey.compareTo(CustomPlanTime.dateKey()) < 0;
    return Column(
      children: [
        ListTile(
          leading: BackButton(
            onPressed: () => setState(() => _detailDate = ''),
          ),
          title: Row(
            children: [
              Expanded(child: Text('$dateKey 总结')),
              IconButton(
                tooltip: '前一天',
                onPressed: () => _changeDay(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                tooltip: '后一天',
                onPressed: () => _changeDay(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          trailing: TextButton(
            onPressed: () => Navigator.pop(context, dateKey),
            child: const Text('切换到这一天'),
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              for (final task in tasks)
                _detailTile(
                  task,
                  _recordFor(data, task.id, dateKey)?.outcome ??
                      CustomOutcome.pending,
                  _recordFor(data, task.id, dateKey)?.notes ?? const [],
                  trailing: _taskActions(task, dateKey, canAddNote: canAddNote),
                ),
              if (tasks.isEmpty) const ListTile(title: Text('这一天没有日行动任务')),
            ],
          ),
        ),
        _summaryEditor(),
      ],
    );
  }

  Widget _buildWeekDetail(CustomPlanData data, String weekKey) {
    final weekTasks = _weekTasks(data, weekKey);
    final currentWeek = CustomPlanTime.weekKeyForDate(CustomPlanTime.dateKey());
    final canAddNote = weekKey.compareTo(currentWeek) < 0;
    return Column(
      children: [
        ListTile(
          leading: BackButton(
            onPressed: () => setState(() => _detailWeek = ''),
          ),
          title: Row(
            children: [
              Expanded(
                child: Text('${CustomPlanTime.weekLabel(weekKey)} 总结'),
              ),
              IconButton(
                tooltip: '上一周',
                onPressed: () => _changeWeek(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              IconButton(
                tooltip: '下一周',
                onPressed: () => _changeWeek(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          trailing: TextButton(
            onPressed: () => Navigator.pop(context, weekKey),
            child: const Text('切换到这一周'),
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              for (final task in weekTasks)
                if (task.kind == CustomTaskKind.weekDaily)
                  _weekDailyStatsTile(data, task, weekKey)
                else
                  _detailTile(
                    task,
                    _recordForTaskInWeek(data, task.id, weekKey)?.outcome ??
                        CustomOutcome.pending,
                    _recordForTaskInWeek(data, task.id, weekKey)?.notes ??
                        const [],
                    trailing: _taskActions(
                      task,
                      _recordForTaskInWeek(data, task.id, weekKey)?.slotDate ??
                          CustomPlanTime.datesOfWeek(weekKey).first,
                      canAddNote: canAddNote,
                    ),
                  ),
              if (weekTasks.isEmpty) const ListTile(title: Text('这一周没有周行动任务')),
            ],
          ),
        ),
        _summaryEditor(),
      ],
    );
  }

  Widget _weekDailyStatsTile(
    CustomPlanData data,
    CustomTask task,
    String weekKey,
  ) {
    var completed = 0;
    var skipped = 0;
    var pending = 0;
    for (final date in CustomPlanTime.datesOfWeek(weekKey)) {
      final applies = _dayTasks(data, date).any((item) => item.id == task.id);
      if (!applies) continue;
      final outcome =
          _recordFor(data, task.id, date)?.outcome ?? CustomOutcome.pending;
      switch (outcome) {
        case CustomOutcome.completed:
          completed++;
          break;
        case CustomOutcome.skipped:
          skipped++;
          break;
        case CustomOutcome.pending:
          pending++;
          break;
      }
    }
    return ListTile(
      dense: true,
      title: Text(task.title),
      subtitle: Text('完成 $completed · 跳过 $skipped · 未完成 $pending'),
    );
  }

  Widget _detailTile(
    CustomTask task,
    CustomOutcome outcome,
    List<CustomNote> notes, {
    Widget? trailing,
  }) => ListTile(
    dense: true,
    title: Text(task.title),
    subtitle: Text(
      notes.isEmpty
          ? outcome.label
          : '${outcome.label} · ${notes.map((note) => note.body).join(' / ')}',
    ),
    trailing: trailing,
  );

  Widget _summaryEditor() => Container(
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: Colors.black12)),
    ),
    padding: const EdgeInsets.all(8),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _noteController,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: '手写总结',
            border: OutlineInputBorder(),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(onPressed: _deleteSummary, child: const Text('删除总结')),
            FilledButton(onPressed: _saveSummary, child: const Text('保存总结')),
          ],
        ),
      ],
    ),
  );
}
