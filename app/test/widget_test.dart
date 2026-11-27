import 'package:flutter_test/flutter_test.dart';
import 'package:cizbil/main.dart';
import 'package:cizbil/engine/canvas_controller.dart';
import 'package:cizbil/models/game_models.dart';

void main() {
  testWidgets('Karalama lobi ekranı birebir yüklenir', (WidgetTester tester) async {
    await tester.pumpWidget(const KaralamaApp());
    expect(find.text('Karalama'), findsOneWidget);
    expect(find.text('Oda kur'), findsOneWidget);
    expect(find.text('Kodla katıl'), findsOneWidget);
  });

  test('CanvasController çoklu çizgi, şekil ve geri alınabilir temizleme testi', () {
    final controller = CanvasController();
    expect(controller.hasStrokes, isFalse);

    for (int i = 0; i < 3; i++) {
      controller.startStroke(
        id: 's_$i',
        tool: DrawTool.pen,
        colorValue: 0xFFE5484D,
        normalizedWidth: 0.022,
        normalizedPoint: Offset(0.1 * i, 0.2),
      );
      controller.appendStrokePoints('s_$i', [Offset(0.1 * i + 0.2, 0.5)]);
      controller.endStroke('s_$i');
    }

    expect(controller.history.length, 3);
    expect(controller.clearUndoable(), isTrue);
    expect(controller.history.length, 4);

    // Geri alınca tüm önceki çizgiler korunmalı
    expect(controller.undo(), isTrue);
    expect(controller.history.length, 3);
    controller.dispose();
  });
}
