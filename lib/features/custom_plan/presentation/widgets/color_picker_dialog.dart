import 'dart:math' as math;

import 'package:flutter/material.dart';

/// HSV 取色器：色环 + 饱和度/明度面板 + HEX 输入 + 实时预览。
Future<Color?> showColorPicker({
  required BuildContext context,
  required Color initialColor,
  required String title,
}) {
  return showDialog<Color>(
    context: context,
    builder: (_) => _ColorPickerDialog(
      initialColor: initialColor,
      title: title,
    ),
  );
}

class _ColorPickerDialog extends StatefulWidget {
  final Color initialColor;
  final String title;

  const _ColorPickerDialog({
    required this.initialColor,
    required this.title,
  });

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late HSVColor _hsv;
  late TextEditingController _hexController;
  bool _hexEditing = false;

  static const double _wheelSize = 208.0;
  static const double _wheelStroke = 26.0;
  static const double _panelHeight = 132.0;

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initialColor);
    _hexController = TextEditingController(text: _toHex(_hsv.toColor()));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  String _toHex(Color color) =>
      '#${color.value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

  Color get _color => _hsv.toColor();

  void _applyHex(String text) {
    var value = text.trim().replaceFirst('#', '');
    if (value.length == 6) value = 'FF$value';
    if (value.length != 8) return;
    final parsed = int.tryParse(value, radix: 16);
    if (parsed == null) return;
    final incoming = HSVColor.fromColor(Color(parsed));
    setState(() {
      _hsv = incoming;
    });
  }

  void _onWheelPointer(Offset local) {
    final center = Offset(_wheelSize / 2, _wheelSize / 2);
    final dx = local.dx - center.dx;
    final dy = local.dy - center.dy;
    var degrees = math.atan2(dy, dx) * 180 / math.pi;
    if (degrees < 0) degrees += 360;
    setState(() {
      _hsv = _hsv.withHue(degrees);
      if (!_hexEditing) _hexController.text = _toHex(_color);
    });
  }

  void _onPanelPointer(Offset local, Size size) {
    final s = (local.dx / size.width).clamp(0.0, 1.0);
    final v = 1 - (local.dy / size.height).clamp(0.0, 1.0);
    setState(() {
      _hsv = _hsv.withSaturation(s).withValue(v);
      if (!_hexEditing) _hexController.text = _toHex(_color);
    });
  }

  @override
  Widget build(BuildContext context) {
    final hueColor = HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor();
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTapDown: (d) => _onWheelPointer(d.localPosition),
              onPanUpdate: (d) => _onWheelPointer(d.localPosition),
              child: SizedBox(
                width: _wheelSize,
                height: _wheelSize,
                child: CustomPaint(
                  painter: _HueWheelPainter(stroke: _wheelStroke),
                  child: Center(
                    child: Container(
                      width: _wheelSize - _wheelStroke * 2 - 8,
                      height: _wheelSize - _wheelStroke * 2 - 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _color,
                        border: Border.all(color: Colors.black26, width: 1),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _toHex(_color),
                        style: TextStyle(
                          fontSize: 11,
                          color: _hsv.value > 0.6 && _hsv.saturation < 0.6
                              ? Colors.black87
                              : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) => GestureDetector(
                onTapDown: (d) => _onPanelPointer(
                  d.localPosition,
                  Size(constraints.maxWidth, _panelHeight),
                ),
                onPanUpdate: (d) => _onPanelPointer(
                  d.localPosition,
                  Size(constraints.maxWidth, _panelHeight),
                ),
                child: Container(
                  height: _panelHeight,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    gradient: LinearGradient(
                      colors: [Colors.white, hueColor],
                    ),
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00000000), Colors.black],
                      ),
                    ),
                    alignment: Alignment(
                      _hsv.saturation * 2 - 1,
                      (1 - _hsv.value) * 2 - 1,
                    ),
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: const [
                          BoxShadow(color: Colors.black45, blurRadius: 3),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _hexController,
              decoration: const InputDecoration(
                labelText: '颜色值，如 #FF5C6BC0',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (text) {
                setState(() => _hexEditing = true);
                _applyHex(text);
              },
              onEditingComplete: () => setState(() => _hexEditing = false),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _color),
          child: const Text('使用此颜色'),
        ),
      ],
    );
  }
}

class _HueWheelPainter extends CustomPainter {
  final double stroke;

  const _HueWheelPainter({required this.stroke});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - stroke / 2;
    const segments = 240;
    for (var i = 0; i < segments; i++) {
      final start = i * 2 * math.pi / segments;
      final sweep = (i + 2) * 2 * math.pi / segments - start;
      final paint = Paint()
        ..color = HSVColor.fromAHSV(1, i * 360 / segments, 1, 1).toColor()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HueWheelPainter oldDelegate) =>
      oldDelegate.stroke != stroke;
}
