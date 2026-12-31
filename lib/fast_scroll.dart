import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

class Heading {
  const Heading(this.offset, this.level, this.text);

  /// Vị trí đầu dòng tiêu đề trong tài liệu.
  final int offset;
  final int level;
  final String text;
}

/// Tìm các dòng tiêu đề trong Delta của Quill.
List<Heading> findHeadings(List<dynamic> ops) {
  final result = <Heading>[];
  final line = StringBuffer();
  var position = 0;
  var lineStart = 0;
  for (final op in ops) {
    final insert = op['insert'];
    if (insert is! String) {
      position++; // ảnh, đường kẻ, công thức: dài 1 ký tự
      continue;
    }
    final parts = insert.split('\n');
    for (var i = 0; i < parts.length; i++) {
      line.write(parts[i]);
      position += parts[i].length;
      if (i == parts.length - 1) break;
      final level = op['attributes']?['header'];
      final text = line.toString().trim();
      if (level is int && text.isNotEmpty) {
        result.add(Heading(lineStart, level, text));
      }
      position++;
      lineStart = position;
      line.clear();
    }
  }
  return result;
}

/// Một điểm có thể nhảy tới.
class ScrollStop {
  const ScrollStop(this.pixels, this.level, this.label);

  final double pixels;
  final int level;
  final String label;
}

/// Thanh kéo nhanh bên phải. Có điểm dừng thì nhảy tới từng điểm,
/// không có thì cuộn nhanh bình thường.
class FastScroller extends StatefulWidget {
  const FastScroller({
    super.key,
    required this.controller,
    required this.stops,
    required this.child,
  });

  final ScrollController controller;
  final List<ScrollStop> Function() stops;
  final Widget child;

  @override
  State<FastScroller> createState() => _FastScrollerState();
}

class _FastScrollerState extends State<FastScroller> {
  static const _thumbHeight = 56.0;
  static const _labelHeight = 28.0;

  Timer? _hideTimer;
  bool _visible = false;
  bool _dragging = false;
  double _dragY = 0;
  int _active = 0;
  List<ScrollStop> _stops = const [];

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _show() {
    _hideTimer?.cancel();
    if (!_dragging) {
      _hideTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _visible = false);
      });
    }
    setState(() => _visible = true);
  }

  /// Vị trí các nhãn dọc thanh kéo (tâm nhãn), không đè lên nhau.
  List<double> _labelCenters(double track, double max) {
    final gap = _stops.length < 2
        ? 0.0
        : math.min(_labelHeight + 4, track / (_stops.length - 1));
    final ys = [for (final s in _stops) s.pixels / max * track];
    for (var i = 1; i < ys.length; i++) {
      ys[i] = math.max(ys[i], ys[i - 1] + gap);
    }
    for (var i = ys.length - 1; i >= 0; i--) {
      final limit = i == ys.length - 1 ? track : ys[i + 1] - gap;
      ys[i] = math.min(ys[i], limit);
    }
    return [for (final y in ys) y + _thumbHeight / 2];
  }

  void _drag(double delta, double track) {
    final position = widget.controller.position;
    final max = position.maxScrollExtent;
    if (max <= 0 || track <= 0) return;
    setState(() {
      _dragY = (_dragY + delta).clamp(0.0, track);
      if (_stops.isEmpty) {
        widget.controller.jumpTo(_dragY / track * max);
        return;
      }
      final centers = _labelCenters(track, max);
      final finger = _dragY + _thumbHeight / 2;
      var best = 0;
      for (var i = 1; i < centers.length; i++) {
        if ((centers[i] - finger).abs() < (centers[best] - finger).abs()) {
          best = i;
        }
      }
      _active = best;
      widget.controller.jumpTo(_stops[best].pixels.clamp(0.0, max));
    });
  }

  void _endDrag() {
    _dragging = false;
    _show();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.axis == Axis.vertical && n is ScrollUpdateNotification) {
          _show();
        }
        return false;
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final track = constraints.maxHeight - _thumbHeight;
          return Stack(
            children: [
              Positioned.fill(child: widget.child),
              if (_visible && widget.controller.hasClients)
                ..._overlay(context, track),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _overlay(BuildContext context, double track) {
    final position = widget.controller.position;
    final max = position.maxScrollExtent;
    if (max <= 0 || track <= 0) return const [];
    final colors = Theme.of(context).colorScheme;
    final top = _dragging
        ? _dragY.clamp(0.0, track)
        : (position.pixels / max).clamp(0.0, 1.0) * track;

    final labels = <Widget>[];
    if (_dragging && _stops.isNotEmpty) {
      final centers = _labelCenters(track, max);
      // Quá nhiều tiêu đề thì chỉ hiện tên đang chọn.
      final showAll = track / _stops.length >= _labelHeight;
      for (var i = 0; i < _stops.length; i++) {
        if (!showAll && i != _active) continue;
        final selected = i == _active;
        labels.add(Positioned(
          right: 48,
          top: centers[i] - _labelHeight / 2,
          height: _labelHeight,
          child: IgnorePointer(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 220),
              padding: EdgeInsets.only(
                  left: 10 + (_stops[i].level - 1) * 10.0, right: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? colors.primary : colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _stops[i].label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 13,
                    color: selected ? colors.onPrimary : colors.onSurface),
              ),
            ),
          ),
        ));
      }
    }

    return [
      ...labels,
      Positioned(
        right: 0,
        top: top,
        width: 40,
        height: _thumbHeight,
        child: GestureDetector(
          key: const Key('fast-thumb'),
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: (_) {
            _hideTimer?.cancel();
            setState(() {
              _dragging = true;
              _dragY = top;
              _stops = widget.stops();
            });
          },
          onVerticalDragUpdate: (d) => _drag(d.delta.dy, track),
          onVerticalDragEnd: (_) => _endDrag(),
          onVerticalDragCancel: _endDrag,
          child: Container(
            margin: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius:
                  const BorderRadius.horizontal(left: Radius.circular(16)),
            ),
            child: Icon(Icons.unfold_more,
                size: 20, color: colors.onPrimaryContainer),
          ),
        ),
      ),
    ];
  }
}
