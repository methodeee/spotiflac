import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotiflac/widgets/desktop/desktop_commands.dart';
import 'package:spotiflac/services/shell_navigation_service.dart';
import 'package:spotiflac/widgets/desktop/gamepad_navigation.dart';

void main() {
  testWidgets('controller crosses focus scopes and B invokes back', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    var buttons = 0;
    final commands = <DesktopCommand>[];
    const channel = MethodChannel('com.spotiflac.app/window');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (call) async => <String, int>{'buttons': buttons, 'x': 0, 'y': 0},
        );
    final left = FocusNode();
    final right = FocusNode();
    await tester.pumpWidget(
      MaterialApp(
        home: GamepadNavigation(
          onCommand: commands.add,
          child: Row(
            children: [
              FocusScope(
                child: ElevatedButton(
                  focusNode: left,
                  onPressed: () {},
                  child: const Text('Rail'),
                ),
              ),
              FocusScope(
                child: ElevatedButton(
                  focusNode: right,
                  onPressed: () {},
                  child: const Text('Page'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    left.requestFocus();
    await tester.pump();
    buttons = 8;
    await tester.pump(const Duration(milliseconds: 70));
    await tester.pump();
    expect(right.hasPrimaryFocus, isTrue);
    buttons = 0;
    await tester.pump(const Duration(milliseconds: 70));
    buttons = 0x2000;
    await tester.pump(const Duration(milliseconds: 70));
    expect(commands, contains(DesktopCommand.back));
    await tester.pumpWidget(const SizedBox.shrink());
    left.dispose();
    right.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  testWidgets(
    'search selection does not open editing and down reaches albums',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      var buttons = 0;
      var opened = 0;
      final search = FocusNode();
      final tab = FocusNode();
      const channel = MethodChannel('com.spotiflac.app/window');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (_) async => <String, int>{'buttons': buttons, 'x': 0, 'y': 0},
          );
      await tester.pumpWidget(
        MaterialApp(
          home: GamepadNavigation(
            onCommand: (_) {},
            child: Column(
              children: [
                GamepadTarget(
                  onActivate: search.requestFocus,
                  child: Material(child: TextField(focusNode: search)),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ElevatedButton(
                    focusNode: tab,
                    onPressed: () {},
                    child: const Text('Albums'),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: GamepadTarget(
                    onActivate: () => opened++,
                    child: const SizedBox(
                      width: 180,
                      height: 180,
                      child: Text('Cover'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      Future<void> press(int value) async {
        buttons = 0;
        await tester.pump(const Duration(milliseconds: 70));
        buttons = value;
        await tester.pump(const Duration(milliseconds: 70));
        await tester.pump();
      }

      tab.requestFocus();
      await tester.pump();
      await press(1);
      expect(search.hasFocus, isFalse);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'GamepadTarget');
      await press(0x1000);
      expect(search.hasPrimaryFocus, isTrue);
      await press(2);
      expect(tab.hasPrimaryFocus, isTrue);
      await press(2);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'GamepadTarget');
      await press(0x1000);
      expect(opened, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      search.dispose();
      tab.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    },
  );
  testWidgets('home scrolls before leaving for the player', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    var buttons = 0;
    const channel = MethodChannel('com.spotiflac.app/window');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) async => <String, int>{'buttons': buttons, 'x': 0, 'y': 0},
        );
    final first = FocusNode();
    final player = FocusNode();
    final scroll = ScrollController();
    await tester.pumpWidget(
      MaterialApp(
        home: GamepadNavigation(
          onCommand: (_) {},
          child: Column(
            children: [
              SizedBox(
                height: 200,
                child: GamepadZone(
                  zone: GamepadRegion.home,
                  child: SingleChildScrollView(
                    controller: scroll,
                    child: Column(
                      children: [
                        ElevatedButton(
                          focusNode: first,
                          onPressed: () {},
                          child: const Text('First'),
                        ),
                        const SizedBox(height: 350),
                        ElevatedButton(
                          onPressed: () {},
                          child: const Text('Next section'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              GamepadZone(
                zone: GamepadRegion.player,
                child: ElevatedButton(
                  focusNode: player,
                  onPressed: () {},
                  child: const Text('Player'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    first.requestFocus();
    await tester.pump();
    buttons = 2;
    await tester.pump(const Duration(milliseconds: 70));
    buttons = 0;
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(scroll.offset, greaterThan(0));
    expect(player.hasFocus, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    first.dispose();
    player.dispose();
    scroll.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  testWidgets('left stays in the shelf before returning to the sidebar', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    var buttons = 0;
    const channel = MethodChannel('com.spotiflac.app/window');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) async => <String, int>{'buttons': buttons, 'x': 0, 'y': 0},
        );
    final sidebar = FocusNode();
    final first = FocusNode();
    final second = FocusNode();
    final scroll = ScrollController();
    await tester.pumpWidget(
      MaterialApp(
        home: GamepadNavigation(
          onCommand: (_) {},
          child: Row(
            children: [
              GamepadZone(
                zone: GamepadRegion.sidebar,
                child: ElevatedButton(
                  focusNode: sidebar,
                  onPressed: () {},
                  child: const Text('Home'),
                ),
              ),
              Expanded(
                child: GamepadZone(
                  zone: GamepadRegion.home,
                  child: GamepadShelf(
                    controller: scroll,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      controller: scroll,
                      children: [
                        ElevatedButton(
                          focusNode: first,
                          onPressed: () {},
                          child: const Text('First'),
                        ),
                        ElevatedButton(
                          focusNode: second,
                          onPressed: () {},
                          child: const Text('Second'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    Future<void> press(int value) async {
      buttons = 0;
      await tester.pump(const Duration(milliseconds: 70));
      buttons = value;
      await tester.pump(const Duration(milliseconds: 70));
      await tester.pump();
    }

    second.requestFocus();
    await tester.pump();
    await press(4);
    expect(first.hasPrimaryFocus, isTrue);
    await press(4);
    expect(sidebar.hasPrimaryFocus, isTrue);
    await press(8);
    expect(first.hasPrimaryFocus, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    sidebar.dispose();
    first.dispose();
    second.dispose();
    scroll.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  testWidgets('recent rows prefer primary action except when moving right', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    var buttons = 0;
    const channel = MethodChannel('com.spotiflac.app/window');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) async => <String, int>{'buttons': buttons, 'x': 0, 'y': 0},
        );
    final search = FocusNode();
    final row1 = FocusNode(debugLabel: "row1");
    final remove1 = FocusNode(debugLabel: "remove1");
    final row2 = FocusNode(debugLabel: "row2");
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GamepadNavigation(
            onCommand: (_) {},
            child: GamepadZone(
              zone: GamepadRegion.home,
              child: Column(
                children: [
                  ElevatedButton(
                    focusNode: search,
                    onPressed: () {},
                    child: const Text('Search'),
                  ),
                  GamepadRecentRow(
                    child: Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            focusNode: row1,
                            onPressed: () {},
                            child: const Text('Recent 1'),
                          ),
                        ),
                        GamepadSecondary(
                          child: IconButton(
                            focusNode: remove1,
                            onPressed: () {},
                            icon: const Icon(Icons.close),
                          ),
                        ),
                      ],
                    ),
                  ),
                  GamepadRecentRow(
                    child: Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            focusNode: row2,
                            onPressed: () {},
                            child: const Text('Recent 2'),
                          ),
                        ),
                        GamepadSecondary(
                          child: IconButton(
                            onPressed: () {},
                            icon: const Icon(Icons.close),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> press(int value) async {
      buttons = 0;
      await tester.pump(const Duration(milliseconds: 70));
      buttons = value;
      await tester.pump(const Duration(milliseconds: 70));
      await tester.pump();
    }

    search.requestFocus();
    await tester.pump();
    await press(2);
    expect(row1.hasPrimaryFocus, isTrue);
    await press(8);
    expect(remove1.hasPrimaryFocus, isTrue);
    await press(4);
    expect(row1.hasPrimaryFocus, isTrue);
    await press(2);
    expect(row2.hasPrimaryFocus, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    search.dispose();
    row1.dispose();
    remove1.dispose();
    row2.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  testWidgets('home search back is limited to the home tab', (tester) async {
    final owner = Object();
    var calls = 0;
    ShellNavigationService.registerHomeSearchBack(owner, () {
      calls++;
      return true;
    });
    ShellNavigationService.syncState(currentTabIndex: 1, showRepoTab: false);
    expect(ShellNavigationService.dismissHomeSearch(), isFalse);
    expect(calls, 0);
    ShellNavigationService.syncState(currentTabIndex: 0, showRepoTab: false);
    expect(ShellNavigationService.dismissHomeSearch(), isTrue);
    expect(calls, 1);
    ShellNavigationService.unregisterHomeSearchBack(owner);
    await tester.pump();
  });
  testWidgets('controller ignores covered routes and can return to them', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    var buttons = 0;
    var backgroundActivations = 0;
    var foregroundActivations = 0;
    const channel = MethodChannel('com.spotiflac.app/window');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) async => <String, int>{'buttons': buttons, 'x': 0, 'y': 0},
        );
    final navigator = GlobalKey<NavigatorState>();
    final background = FocusNode();
    final foreground = FocusNode();
    await tester.pumpWidget(
      MaterialApp(
        home: GamepadNavigation(
          onCommand: (_) {},
          child: Navigator(
            key: navigator,
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    focusNode: background,
                    onPressed: () => backgroundActivations++,
                    child: const Text('Search result'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    background.requestFocus();
    await tester.pump();
    navigator.currentState!.push(
      PageRouteBuilder<void>(
        opaque: false,
        pageBuilder: (_, __, ___) => Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(
            child: ElevatedButton(
              focusNode: foreground,
              onPressed: () => foregroundActivations++,
              child: const Text('Artist'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> press(int value) async {
      buttons = 0;
      await tester.pump(const Duration(milliseconds: 70));
      buttons = value;
      await tester.pump(const Duration(milliseconds: 70));
      await tester.pump();
    }

    await press(2);
    await press(0x1000);
    expect(backgroundActivations, 0);
    expect(foregroundActivations, 1);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    await press(2);
    await press(0x1000);
    expect(backgroundActivations, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    background.dispose();
    foreground.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  testWidgets('root dialog blocks nested page until dismissed', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    var buttons = 0;
    var backgroundActions = 0;
    var dialogActions = 0;
    const channel = MethodChannel('com.spotiflac.app/window');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) async => <String, int>{'buttons': buttons, 'x': 0, 'y': 0},
        );
    final root = GlobalKey<NavigatorState>();
    final background = FocusNode();
    final dialogButton = FocusNode();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: root,
        builder: (_, child) => GamepadNavigation(
          onCommand: (_) => root.currentState!.pop(),
          child: child!,
        ),
        home: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  focusNode: background,
                  onPressed: () => backgroundActions++,
                  child: const Text('Background'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    background.requestFocus();
    await tester.pump();
    showDialog<void>(
      context: root.currentContext!,
      builder: (_) => AlertDialog(
        content: ElevatedButton(
          focusNode: dialogButton,
          onPressed: () => dialogActions++,
          child: const Text('Dialog'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> press(int value) async {
      buttons = 0;
      await tester.pump(const Duration(milliseconds: 70));
      buttons = value;
      await tester.pump(const Duration(milliseconds: 70));
      await tester.pump();
    }

    await press(2);
    await press(0x1000);
    expect(backgroundActions, 0);
    expect(dialogActions, 1);
    await press(0x2000);
    await tester.pumpAndSettle();
    await press(2);
    await press(0x1000);
    expect(backgroundActions, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    background.dispose();
    dialogButton.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  testWidgets('up from player returns to active page instead of sidebar', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    var buttons = 0;
    const channel = MethodChannel('com.spotiflac.app/window');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) async => <String, int>{'buttons': buttons, 'x': 0, 'y': 0},
        );
    final player = FocusNode();
    final content = FocusNode();
    final sidebar = FocusNode();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GamepadNavigation(
            onCommand: (_) {},
            child: Column(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      GamepadZone(
                        zone: GamepadRegion.sidebar,
                        child: ElevatedButton(
                          focusNode: sidebar,
                          onPressed: () {},
                          child: const Text('Sidebar'),
                        ),
                      ),
                      Expanded(
                        child: GamepadZone(
                          zone: GamepadRegion.home,
                          child: Center(
                            child: ElevatedButton(
                              focusNode: content,
                              onPressed: () {},
                              child: const Text('Artist'),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                GamepadZone(
                  zone: GamepadRegion.player,
                  child: ElevatedButton(
                    focusNode: player,
                    onPressed: () {},
                    child: const Text('Player'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    player.requestFocus();
    await tester.pump();
    buttons = 1;
    await tester.pump(const Duration(milliseconds: 70));
    await tester.pump();
    expect(content.hasPrimaryFocus, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    player.dispose();
    content.dispose();
    sidebar.dispose();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
  testWidgets('sidebar enters each active tab and skips inactive tabs', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    var buttons = 0;
    var selected = 0;
    late StateSetter changeTab;
    const channel = MethodChannel('com.spotiflac.app/window');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) async => <String, int>{'buttons': buttons, 'x': 0, 'y': 0},
        );
    final sidebar = FocusNode();
    final nodes = List.generate(4, (i) => FocusNode(debugLabel: 'tab-$i'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GamepadNavigation(
            onCommand: (_) {},
            child: StatefulBuilder(
              builder: (context, setState) {
                changeTab = setState;
                return Row(
                  children: [
                    GamepadZone(
                      zone: GamepadRegion.sidebar,
                      child: ElevatedButton(
                        focusNode: sidebar,
                        onPressed: () {},
                        child: const Text('Sidebar'),
                      ),
                    ),
                    Expanded(
                      child: GamepadZone(
                        zone: GamepadRegion.home,
                        child: Stack(
                          children: [
                            for (var i = 0; i < nodes.length; i++)
                              TickerMode(
                                enabled: i == selected,
                                child: ElevatedButton(
                                  focusNode: nodes[i],
                                  onPressed: () {},
                                  child: Text('Page $i'),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    for (final index in [0, 1, 2, 3, 1, 0]) {
      changeTab(() => selected = index);
      sidebar.requestFocus();
      await tester.pump();
      buttons = 0;
      await tester.pump(const Duration(milliseconds: 70));
      buttons = 8;
      await tester.pump(const Duration(milliseconds: 70));
      await tester.pump();
      expect(
        nodes[index].hasPrimaryFocus,
        isTrue,
        reason: 'must enter active tab $index',
      );
    }
    await tester.pumpWidget(const SizedBox.shrink());
    sidebar.dispose();
    for (final node in nodes) {
      node.dispose();
    }
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });
}
