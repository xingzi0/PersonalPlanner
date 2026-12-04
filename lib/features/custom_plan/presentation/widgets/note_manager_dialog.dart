import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/custom_plan.dart';
import '../../providers/custom_plan_provider.dart';
import 'time_input.dart';

/// 备注管理弹窗：追加、编辑、删除单条备注，可选管理完成记录的时间。
///
/// 当 [weekTaskId] 不为空时，操作的是任务级的周行动备注（与日行动备注互不相干）。
class NoteManagerDialog extends ConsumerStatefulWidget {
  final String taskId;
  final String slotDate;
  final String taskTitle;
  final List<CustomNote> notes;
  final bool canAddNote;
  final bool canEditTime;
  final String? startTime;
  final String? endTime;
  final String? weekTaskId;

  const NoteManagerDialog({
    super.key,
    required this.taskId,
    required this.slotDate,
    required this.taskTitle,
    required this.notes,
    this.canAddNote = true,
    this.canEditTime = false,
    this.startTime,
    this.endTime,
    this.weekTaskId,
  });

  @override
  ConsumerState<NoteManagerDialog> createState() => _NoteManagerDialogState();
}

class _NoteManagerDialogState extends ConsumerState<NoteManagerDialog> {
  final TextEditingController _controller = TextEditingController();
  late final TextEditingController _startController;
  late final TextEditingController _endController;

  @override
  void initState() {
    super.initState();
    _startController = TextEditingController(text: widget.startTime ?? '');
    _endController = TextEditingController(text: widget.endTime ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    _startController.dispose();
    _endController.dispose();
    super.dispose();
  }

  bool get _isTaskNote => widget.weekTaskId != null;

  Future<void> _append() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final notifier = ref.read(customPlanProvider.notifier);
    if (_isTaskNote) {
      await notifier.addTaskNote(taskId: widget.weekTaskId!, body: text);
    } else {
      await notifier.addNote(
        taskId: widget.taskId,
        slotDate: widget.slotDate,
        body: text,
      );
    }
    _controller.clear();
  }

  Future<void> _edit(CustomNote note) async {
    final controller = TextEditingController(text: note.body);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('编辑备注'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 4,
          decoration: const InputDecoration(hintText: '输入备注内容'),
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
    final text = controller.text.trim();
    if (text.isEmpty) return;
    final notifier = ref.read(customPlanProvider.notifier);
    if (_isTaskNote) {
      await notifier.updateTaskNote(
        taskId: widget.weekTaskId!,
        noteId: note.id,
        body: text,
      );
    } else {
      await notifier.updateNote(
        taskId: widget.taskId,
        slotDate: widget.slotDate,
        noteId: note.id,
        body: text,
      );
    }
  }

  Future<void> _delete(CustomNote note) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('删除备注'),
        content: const Text('确定要删除这条备注吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final notifier = ref.read(customPlanProvider.notifier);
    if (_isTaskNote) {
      await notifier.deleteTaskNote(
        taskId: widget.weekTaskId!,
        noteId: note.id,
      );
    } else {
      await notifier.deleteNote(
        taskId: widget.taskId,
        slotDate: widget.slotDate,
        noteId: note.id,
      );
    }
  }

  Future<void> _saveTime() async {
    final start = normalizePlanTime(_startController.text);
    final end = normalizePlanTime(_endController.text);
    final hasInvalidTime = [_startController.text, _endController.text]
        .any((text) => text.trim().isNotEmpty && normalizePlanTime(text) == null);
    if (hasInvalidTime) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入有效时间，例如 0900')),
      );
      return;
    }
    await ref.read(customPlanProvider.notifier).setRecordTime(
          taskId: widget.taskId,
          slotDate: widget.slotDate,
          startTime: start,
          endTime: end,
        );
  }

  /// 从 provider 读取当前数据，避免弹窗停留在打开那一刻的旧备注列表。
  List<CustomNote> _liveNotes(CustomPlanData? data) {
    if (data == null) return widget.notes;
    if (_isTaskNote) {
      for (final task in data.tasks) {
        if (task.id == widget.weekTaskId) return task.weekNotes;
      }
      return widget.notes;
    }
    for (final record in data.records) {
      if (record.taskId == widget.taskId &&
          record.slotDate == widget.slotDate) {
        return record.notes;
      }
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(customPlanProvider).value;
    final notes = [..._liveNotes(data)]
      ..sort((a, b) {
        if (a.isAuto != b.isAuto) return a.isAuto ? -1 : 1;
        return a.createdAt.compareTo(b.createdAt);
      });
    return Dialog(
      child: SizedBox(
        width: 480,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '备注：${widget.taskTitle}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (widget.canEditTime) ...[
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _startController,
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
                        controller: _endController,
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
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _saveTime,
                    icon: const Icon(Icons.schedule, size: 18),
                    label: const Text('保存时间'),
                  ),
                ),
                const Divider(height: 8),
              ],
              if (notes.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('还没有备注', style: TextStyle(color: Colors.grey)),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: notes.length,
                    itemBuilder: (context, index) {
                      final note = notes[index];
                      return Card(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(note.body),
                                    const SizedBox(height: 2),
                                    Text(
                                      note.createdAt,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: '编辑',
                                onPressed: () => _edit(note),
                                icon: const Icon(Icons.edit_outlined, size: 18),
                              ),
                              IconButton(
                                tooltip: '删除',
                                onPressed: () => _delete(note),
                                icon: const Icon(Icons.delete_outline, size: 18),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              if (widget.canAddNote) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _controller,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: '追加备注',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _append,
                    icon: const Icon(Icons.add),
                    label: const Text('追加'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
