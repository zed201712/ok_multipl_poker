import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'connection_snapshot.dart';

/// 在 debug build 時把 [ConnectionDebugOverlay] 疊在 [child] 上；其他 build 只回傳 [child]。
class ConnectionDebugLayer extends StatelessWidget {
  final Stream<ConnectionSnapshot> snapshots;
  final Widget child;

  const ConnectionDebugLayer({required this.snapshots, required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return child;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned.fill(child: ConnectionDebugOverlay(snapshots: snapshots)),
      ],
    );
  }
}

/// 遊戲桌左上角的除錯按鈕與浮動視窗：顯示 [snapshots] 的完整狀態，變動的欄位標黃。
/// 放在遊戲桌的 Stack 裡鋪滿；只在 debug build 放進畫面，見 docs/specs/debug-connection.md。
class ConnectionDebugOverlay extends StatefulWidget {
  static const buttonKey = Key('connection_debug_button');

  final Stream<ConnectionSnapshot> snapshots;

  const ConnectionDebugOverlay({required this.snapshots, super.key});

  @override
  State<ConnectionDebugOverlay> createState() => _ConnectionDebugOverlayState();
}

class _ConnectionDebugOverlayState extends State<ConnectionDebugOverlay> {
  StreamSubscription<ConnectionSnapshot>? _subscription;
  ConnectionSnapshot? _current;
  Map<String, Map<String, FieldChange>> _changes = {};
  Offset _offset = const Offset(8, 56);

  bool get _isOpen => _subscription != null;

  void _toggle() {
    setState(() {
      if (_isOpen) {
        _subscription!.cancel();
        _subscription = null;
        _current = null;
        _changes = {};
      } else {
        _subscription = widget.snapshots.listen((snapshot) {
          setState(() {
            _changes = diffSnapshots(_current, snapshot);
            _current = snapshot;
          });
        });
      }
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          left: 8,
          top: 8,
          child: FloatingActionButton.small(
            key: ConnectionDebugOverlay.buttonKey,
            heroTag: null,
            onPressed: _toggle,
            child: const Icon(Icons.bug_report),
          ),
        ),
        if (_isOpen) Positioned(left: _offset.dx, top: _offset.dy, child: _panel(context)),
      ],
    );
  }

  Widget _panel(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    const textStyle = TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'monospace');
    final current = _current;
    return Material(
      color: const Color(0xEE1B1B1B),
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: size.width < 440 ? size.width - 16 : 420,
        height: size.height * 0.6,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              onPanUpdate: (d) => setState(() => _offset += d.delta),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                color: Colors.black,
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '連線資訊',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white, size: 18),
                      onPressed: _toggle,
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: current == null
                  ? const Center(child: Text('等待資料…', style: textStyle))
                  : ListView(
                      padding: const EdgeInsets.all(8),
                      children: [for (final section in current.sections.entries) ..._section(section, textStyle)],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _section(MapEntry<String, Map<String, String>> section, TextStyle textStyle) {
    final changes = _changes[section.key] ?? const {};
    final removed = changes.entries.where((e) => e.value.removed);
    return [
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 2),
        child: Text(section.key, style: textStyle.copyWith(fontWeight: FontWeight.bold, fontSize: 13)),
      ),
      if (section.value.isEmpty && removed.isEmpty) Text('（空）', style: textStyle.copyWith(color: Colors.white54)),
      for (final field in section.value.entries)
        ConnectionFieldRow(path: field.key, value: field.value, change: changes[field.key]),
      for (final field in removed)
        ConnectionFieldRow(path: field.key, value: field.value.oldValue!, change: field.value),
    ];
  }
}

/// 視窗裡的一列欄位；[change] 不是 null 時標黃，並寫出舊值或以刪除線表示已消失。
class ConnectionFieldRow extends StatelessWidget {
  final String path;
  final String value;
  final FieldChange? change;

  const ConnectionFieldRow({required this.path, required this.value, this.change, super.key});

  @override
  Widget build(BuildContext context) {
    final change = this.change;
    final color = change == null ? Colors.white : Colors.black;
    final style = TextStyle(color: color, fontSize: 12, fontFamily: 'monospace');
    return Container(
      color: change == null ? null : const Color(0xFFFFE27A),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      child: Wrap(
        spacing: 8,
        children: [
          Text(path, style: style.copyWith(color: change == null ? Colors.white70 : Colors.black87)),
          Text(value, style: change?.removed == true ? style.copyWith(decoration: TextDecoration.lineThrough) : style),
          if (change != null && !change.removed) Text('← ${change.oldValue ?? '（無）'}', style: style),
        ],
      ),
    );
  }
}
