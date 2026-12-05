import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/debug_connection/connection_debug_overlay.dart';
import 'package:ok_multipl_poker/debug_connection/connection_snapshot.dart';

ConnectionSnapshot _snap(Map<String, String> room) => ConnectionSnapshot({'房間文件': room});

/// 目前標黃的欄位路徑。
Set<String> _changedPaths(WidgetTester tester) => tester
    .widgetList<ConnectionFieldRow>(find.byType(ConnectionFieldRow))
    .where((row) => row.change != null)
    .map((row) => row.path)
    .toSet();

void main() {
  late StreamController<ConnectionSnapshot> snapshots;

  setUp(() => snapshots = StreamController<ConnectionSnapshot>.broadcast());
  tearDown(() => snapshots.close());

  Future<void> pumpOverlay(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ConnectionDebugOverlay(snapshots: snapshots.stream)),
      ),
    );
  }

  testWidgets('點按鈕打開視窗，再點一次關閉', (tester) async {
    await pumpOverlay(tester);
    expect(find.byType(ConnectionFieldRow), findsNothing);

    await tester.tap(find.byKey(ConnectionDebugOverlay.buttonKey));
    await tester.pump();
    snapshots.add(_snap({'a': '1'}));
    await tester.pump();
    expect(find.byType(ConnectionFieldRow), findsOneWidget);

    await tester.tap(find.byKey(ConnectionDebugOverlay.buttonKey));
    await tester.pump();
    expect(find.byType(ConnectionFieldRow), findsNothing);
  });

  testWidgets('黃色只標這次變動的欄位，下一次更新移到新變動的欄位', (tester) async {
    await pumpOverlay(tester);
    await tester.tap(find.byKey(ConnectionDebugOverlay.buttonKey));
    await tester.pump();

    snapshots.add(_snap({'a': '1', 'b': '1'}));
    await tester.pump();
    expect(_changedPaths(tester), isEmpty, reason: '第一次沒有上一次可比');

    snapshots.add(_snap({'a': '2', 'b': '1'}));
    await tester.pump();
    expect(_changedPaths(tester), {'a'});
    expect(find.textContaining('← 1'), findsOneWidget);

    snapshots.add(_snap({'a': '2', 'b': '5'}));
    await tester.pump();
    expect(_changedPaths(tester), {'b'});
  });

  testWidgets('消失的欄位以刪除線顯示舊值並標黃', (tester) async {
    await pumpOverlay(tester);
    await tester.tap(find.byKey(ConnectionDebugOverlay.buttonKey));
    await tester.pump();

    snapshots.add(_snap({'a': '1', 'gone': 'x'}));
    await tester.pump();
    snapshots.add(_snap({'a': '1'}));
    await tester.pump();

    expect(_changedPaths(tester), {'gone'});
    final text = tester.widget<Text>(find.text('x'));
    expect(text.style?.decoration, TextDecoration.lineThrough);
  });

  testWidgets('沒有欄位的區塊顯示（空）', (tester) async {
    await pumpOverlay(tester);
    await tester.tap(find.byKey(ConnectionDebugOverlay.buttonKey));
    await tester.pump();
    snapshots.add(ConnectionSnapshot({'requests': {}}));
    await tester.pump();
    expect(find.text('（空）'), findsOneWidget);
  });
}
