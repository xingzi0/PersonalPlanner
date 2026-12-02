import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/custom_plan.dart';
import '../../providers/custom_plan_provider.dart';

/// 备注管理弹窗：追加、编辑、删除单条备注，逐条完整展示。
///
/// [canAddNote] 为 false 时隐藏追加输入框（规则：当天不能给未完成任务补写备注，
/// 但已经追加过的备注仍可编辑/删除）。
class NoteManagerDialog extends ConsumerStatefulWidget {
  final String taskId;
  final String slotDate;
  final String taskTitle;
  final List<CustomNote> notes;
  final bool canAddNote;

  const NoteManagerDialog({
    super.key,
    required this.taskId,
    required this.slotDate,
    required this.taskTitle,
    required this.notes,
    this.canAddNote = true,
  });

  @override
  ConsumerState<NoteManagerDialog> createState() => _NoteManagerDialogState();
}

class _NoteManagerDialogState extends ConsumerState<NoteManagerDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _append() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    await ref.read(customPlanProvider.notifier).addNote(
          taskId: widget.taskId,
          slotDate: widget.slotDate,
          body: text,
        );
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
    await ref.read(customPlanProvider.notifier).updateNote(
          taskId: widget.taskId,
          slotDate: widget.slotDate,
          noteId: note.id,
          body: text,
        );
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
    await ref.read(customPlanProvider.notifier).deleteNote(
          taskId: widget.taskId,
          slotDate: widget.slotDate,
          noteId: note.id,
        );
  }

  @override
  Widget build(BuildContext context) {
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
              if (widget.notes.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('还没有备注', style: TextStyle(color: Colors.grey)),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: widget.notes.length,
                    itemBuilder: (context, index) {
                      final note = widget.notes[index];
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
