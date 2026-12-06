import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotiflac/widgets/app_search_field.dart';
import 'package:spotiflac/widgets/desktop/desktop_commands.dart';
import 'package:spotiflac/widgets/desktop/gamepad_navigation.dart';

void main() {
  testWidgets('controller search and media shortcuts work together', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    const channel = MethodChannel('com.spotiflac.app/window');
    var buttons = 0;
    var lt = 0;
    var rt = 0;
    final commands = <DesktopCommand>[];
    final controller = TextEditingController();
    final focus = FocusNode();
    var changed = '';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) async => {'buttons': buttons, 'x': 0, 'y': 0, 'lt': lt, 'rt': rt},
        );
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) =>
            GamepadNavigation(onCommand: commands.add, child: child!),
        home: Scaffold(
          body: GamepadTarget(
            onActivate: focus.requestFocus,
            child: AppSearchField(
              controller: controller,
              focusNode: focus,
              hintText: 'Search',
              clearTooltip: 'Clear',
              onClear: () {},
              onChanged: (value) => changed = value,
            ),
          ),
        ),
      ),
    );
    buttons = 0x8000;
    await tester.pump(const Duration(milliseconds: 70));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byType(AlertDialog), findsOneWidget);
    buttons = 0;
    await tester.pump(const Duration(milliseconds: 70));
    // The initially focused key is activated with A, just like on a pad.
    buttons = 0x1000;
    await tester.pump(const Duration(milliseconds: 70));
    await tester.pump();
    expect(controller.text, '1');
    expect(changed, '1');
    buttons = 0;
    await tester.pump(const Duration(milliseconds: 70));
    buttons = 0x4000;
    await tester.pump(const Duration(milliseconds: 70));
    lt = 255;
    await tester.pump(const Duration(milliseconds: 70));
    lt = 0;
    rt = 255;
    await tester.pump(const Duration(milliseconds: 70));
    expect(
      commands,
      containsAll([
        DesktopCommand.playPause,
        DesktopCommand.volumeDown,
        DesktopCommand.volumeUp,
      ]),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    focus.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
}
