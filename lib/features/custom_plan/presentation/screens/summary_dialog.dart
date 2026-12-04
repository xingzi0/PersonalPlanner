import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/custom_plan.dart';
import '../../domain/custom_plan_sort.dart';
import '../../providers/custom_plan_provider.dart';
import '../widgets/note_manager_dialog.dart';

const _completedBg = Color(0xFFE8F5E9);
const _skippedBg = Color(0xFFF5F5F5);
const _pendingBg = Color(0xFFFFEBEE);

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

  void _changeWeek(int delta) {
    final next = CustomPlanTime.dateKeyOf(
      CustomPlanTime.parseDate(_detailWeek).add(Duration(days: 7 * delta)),
    );
    _openWeekDetail(next);
  }

  void _changeDay(int delta) {
    final next = CustomPlanTime.dateKeyOf(
      CustomPlanTime.parseDate(_detailDate).add(Duration(days: delta)),
    );
    _openDayDetail(next);
  }

  List<CustomTask> _dayTasks(CustomPlanData data, String dateKey) =>
      CustomPlanSort.dayTasks(data, dateKey);

  List<CustomTask> _weekTasks(CustomPlanData data, String weekKey) =>
      CustomPlanSort.weekTasks(data, weekKey);

  CustomTask? _taskById(CustomPlanData data, String taskId) {
    for (final task in data.tasks) {
      if (task.id == taskId) return task;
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

  Future<void> _showOutcomeDialog(
    CustomTask task,
    String slotDate,
    CustomOutcome outcome,
  ) async {
    final controller = TextEditingController();
    final startController = TextEditingController();
    final endController = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${outcome.label}：${task.title}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (outcome == CustomOutcome.completed) ...[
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
                maxLines: 3,
                decoration: const InputDecoration(hintText: '备注（可留空）'),
              ),
            ],
          ),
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
    String? startTime;
    String? endTime;
    if (outcome == CustomOutcome.completed) {
      startTime = _normalizeTime(startController.text);
      endTime = _normalizeTime(endController.text);
      if (startController.text.trim().isNotEmpty && startTime == null) return;
      if (endController.text.trim().isNotEmpty && endTime == null) return;
    }
    await ref.read(customPlanProvider.notifier).setOutcome(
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
    String slotDate,
    CustomRecord? record,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => NoteManagerDialog(
        taskId: task.id,
        slotDate: slotDate,
        taskTitle: task.title,
        notes: record?.notes ?? const [],
        canAddNote: true,
        canEditTime: true,
        startTime: record?.startTime,
        endTime: record?.endTime,
      ),
    );
  }

  Widget _taskActions(CustomTask task, String slotDate) => PopupMenuButton<String>(
        tooltip: '补操作',
        onSelected: (value) {
          if (value == 'complete') {
            _showOutcomeDialog(task, slotDate, CustomOutcome.completed);
          } else if (value == 'skip') {
            _showOutcomeDialog(task, slotDate, CustomOutcome.skipped);
          } else if (value == 'notes') {
            final record = CustomPlanSort.recordFor(
              ref.read(customPlanProvider).value ?? CustomPlanData.empty(
                    deviceId: '',
                    now: '',
                  ),
              task.id,
              slotDate,
            );
            _showNoteManager(task, slotDate, record);
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'complete', child: Text('标记完成')),
          PopupMenuItem(value: 'skip', child: Text('标记跳过')),
          PopupMenuItem(value: 'notes', child: Text('管理备注')),
        ],
      );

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
                tabs: const [Tab(text: '日历'), Tab(text: '周历')],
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
    if (_detailDate.isNotEmpty) return _buildDayDetail(data, _detailDate);
    final firstWeekday = (_month.weekday - 1) % 7;
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    return Column(
      children: [
        _monthHeader(),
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
                        child: CircleAvatar(radius: 2, backgroundColor: Colors.blue),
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
    if (_detailWeek.isNotEmpty) return _buildWeekDetail(data, _detailWeek);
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

  Widget _section(String title, Color background, List<Widget> children) =>
      Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text(title, style: const TextStyle(fontWeight: FontWeight.w500)),
            ),
            ...children,
            if (children.isEmpty)
              const Padding(
                padding: EdgeInsets.only(left: 10, bottom: 8),
                child: Text('无', style: TextStyle(color: Colors.grey, fontSize: 12)),
              ),
          ],
        ),
      );

  Widget _buildDayDetail(CustomPlanData data, String dateKey) {
    final completedRecords = CustomPlanSort.dayRecords(
      data,
      dateKey,
      CustomOutcome.completed,
    );
    final skippedRecords = data.records
        .where((record) =>
            !record.deleted &&
            record.slotDate == dateKey &&
            record.outcome == CustomOutcome.skipped)
        .toList()
      ..sort((a, b) =>
          (a.actionedAt ?? '').compareTo(b.actionedAt ?? ''));

    final ended = CustomPlanTime.isEnded(dateKey);
    final actedIds = <String>{
      ...completedRecords.map((r) => r.taskId),
      ...skippedRecords.map((r) => r.taskId),
    };
    final pendingTasks = ended
        ? _dayTasks(data, dateKey)
            .where((task) => !actedIds.contains(task.id))
            .toList()
        : <CustomTask>[];

    return Column(
      children: [
        ListTile(
          leading: BackButton(onPressed: () => setState(() => _detailDate = '')),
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
              _section(
                '已完成',
                _completedBg,
                [
                  for (final record in completedRecords)
                    _recordTile(data, record, dateKey),
                ],
              ),
              _section(
                '跳过',
                _skippedBg,
                [
                  for (final record in skippedRecords)
                    _recordTile(data, record, dateKey),
                ],
              ),
              _section(
                '未完成',
                _pendingBg,
                [
                  for (final task in pendingTasks)
                    ListTile(
                      dense: true,
                      title: Text(task.title),
                      subtitle: Text(task.kind.label),
                      trailing: _taskActions(task, dateKey),
                    ),
                ],
              ),
            ],
          ),
        ),
        _summaryEditor(),
      ],
    );
  }

  Widget _recordTile(CustomPlanData data, CustomRecord record, String slotDate) {
    final task = _taskById(data, record.taskId);
    if (task == null) return const SizedBox.shrink();
    final timeLabel = record.startTime == null
        ? null
        : '${record.startTime}--${record.endTime ?? ''}';
    return ListTile(
      dense: true,
      title: Text(task.title),
      subtitle: Text([
        if (timeLabel != null) timeLabel,
        for (final note in record.notes) note.body,
      ].join(' · ')),
      trailing: _taskActions(task, slotDate),
    );
  }

  Widget _buildWeekDetail(CustomPlanData data, String weekKey) {
    final currentWeek = CustomPlanTime.weekKeyForDate(CustomPlanTime.dateKey());
    final orderedWeekTasks = _weekTasks(data, weekKey);
    final completedRecords = <CustomRecord>[];
    final skippedRecords = <CustomRecord>[];
    final pendingTasks = <CustomTask>[];

    for (final task in orderedWeekTasks) {
      if (task.kind != CustomTaskKind.weekOnce) continue;
      final record = CustomPlanSort.recordInWeek(data, task.id, weekKey);
      if (record == null || record.outcome == CustomOutcome.pending) {
        if (weekKey.compareTo(currentWeek) < 0) pendingTasks.add(task);
      } else if (record.outcome == CustomOutcome.completed) {
        completedRecords.add(record);
      } else {
        skippedRecords.add(record);
      }
    }
    skippedRecords.sort((a, b) =>
        (a.actionedAt ?? '').compareTo(b.actionedAt ?? ''));

    final completedChildren = <Widget>[];
    for (final record in completedRecords) {
      completedChildren.add(
        _recordTile(
          data,
          record,
          CustomPlanSort.recordInWeek(data, record.taskId, weekKey)?.slotDate ??
              CustomPlanTime.datesOfWeek(weekKey).first,
        ),
      );
    }
    for (final kind in [CustomTaskKind.weekDaily, CustomTaskKind.daily]) {
      for (final task in CustomPlanSort.statsTasks(data, weekKey, kind)) {
        final stats = CustomPlanSort.statsForTask(data, task, weekKey);
        if (stats.total == 0) continue;
        completedChildren.add(_statsTile(task, stats));
      }
    }

    return Column(
      children: [
        ListTile(
          leading: BackButton(onPressed: () => setState(() => _detailWeek = '')),
          title: Row(
            children: [
              Expanded(child: Text('${CustomPlanTime.weekLabel(weekKey)} 总结')),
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
              _section('已完成', _completedBg, completedChildren),
              _section(
                '跳过',
                _skippedBg,
                [
                  for (final record in skippedRecords)
                    _recordTile(
                      data,
                      record,
                      CustomPlanSort.recordInWeek(
                                data,
                                record.taskId,
                                weekKey,
                              )?.slotDate ??
                          CustomPlanTime.datesOfWeek(weekKey).first,
                    ),
                ],
              ),
              _section(
                '未完成',
                _pendingBg,
                [
                  for (final task in pendingTasks)
                    ListTile(
                      dense: true,
                      title: Text(task.title),
                      subtitle: const Text('本周单次任务'),
                    ),
                ],
              ),
            ],
          ),
        ),
        _summaryEditor(),
      ],
    );
  }

  Widget _statsTile(
    CustomTask task,
    ({int completed, int skipped, int pending, int total}) stats,
  ) =>
      ListTile(
        dense: true,
        title: Text('${task.kind.label}："${task.title}"'),
        subtitle: Text(
          '已完成：${stats.completed}/${stats.total} · '
          '跳过：${stats.skipped}/${stats.total} · '
          '未完成：${stats.pending}/${stats.total}',
        ),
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
                TextButton(
                  onPressed: _deleteSummary,
                  child: const Text('删除总结'),
                ),
                FilledButton(
                  onPressed: _saveSummary,
                  child: const Text('保存总结'),
                ),
              ],
            ),
          ],
        ),
      );
}
