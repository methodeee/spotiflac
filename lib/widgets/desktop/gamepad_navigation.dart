import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderIgnorePointer;
import 'package:flutter/services.dart';
import 'package:spotiflac/widgets/desktop/desktop_commands.dart';
import 'package:spotiflac/services/shell_navigation_service.dart';
import 'package:spotiflac/widgets/app_search_field.dart';
import 'package:spotiflac/widgets/desktop/gamepad_keyboard.dart';

/// Windows XInput navigation, shared by the windowed and fullscreen layouts.
class GamepadNavigation extends StatefulWidget {
  const GamepadNavigation({
    super.key,
    required this.child,
    required this.onCommand,
  });
  final Widget child;
  final ValueChanged<DesktopCommand> onCommand;

  @override
  State<GamepadNavigation> createState() => _GamepadNavigationState();
}

class _GamepadNavigationState extends State<GamepadNavigation> {
  static const _channel = MethodChannel('com.spotiflac.app/window');
  static const _deadZone = 16000;
  Timer? _timer;
  bool _polling = false;
  bool _active = false;
  int _buttons = 0;
  TraversalDirection? _direction;
  DateTime _nextRepeat = DateTime(0);
  int _volumeDirection = 0;
  DateTime _nextVolumeRepeat = DateTime(0);
  final _surface = GlobalKey();

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focusChanged);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
      _timer = Timer.periodic(const Duration(milliseconds: 60), (_) => _poll());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    FocusManager.instance.removeListener(_focusChanged);
    super.dispose();
  }

  void _focusChanged() {
    if (mounted && _active) setState(() {});
  }

  Future<void> _poll() async {
    if (_polling) return;
    _polling = true;
    try {
      final state = await _channel.invokeMapMethod<String, dynamic>(
        'gamepadState',
      );
      if (!mounted) return;
      if (state == null) {
        _buttons = 0;
        _direction = null;
        _volumeDirection = 0;
        if (_active) setState(() => _active = false);
        return;
      }
      final buttons = state['buttons'] as int;
      final x = state['x'] as int;
      final y = state['y'] as int;
      final pressed = buttons & ~_buttons;
      _buttons = buttons;
      TraversalDirection? direction;
      if (buttons & 1 != 0 || y > _deadZone) {
        direction = TraversalDirection.up;
      } else if (buttons & 2 != 0 || y < -_deadZone) {
        direction = TraversalDirection.down;
      } else if (buttons & 4 != 0 || x < -_deadZone) {
        direction = TraversalDirection.left;
      } else if (buttons & 8 != 0 || x > _deadZone) {
        direction = TraversalDirection.right;
      }
      final now = DateTime.now();
      if (direction != null &&
          (direction != _direction || now.isAfter(_nextRepeat))) {
        _showFocus();
        _move(direction);
        _nextRepeat = now.add(
          Duration(milliseconds: direction == _direction ? 150 : 400),
        );
      }
      _direction = direction;
      if (_active) setState(() {});
      if (pressed & 0x1000 != 0) {
        _showFocus();
        final focus = FocusManager.instance.primaryFocus;
        if (focus == null || !_candidates().contains(focus)) {
          final candidates = _candidates();
          if (candidates.isNotEmpty) candidates.first.requestFocus();
        } else {
          final target = focus.context;
          if (target != null && target.mounted) {
            final search = _searchFor(focus);
            if (search != null) {
              _openSearch(search);
            } else {
              Actions.maybeInvoke(target, const ActivateIntent());
            }
          }
        }
      }
      if (pressed & 0x4000 != 0) widget.onCommand(DesktopCommand.playPause);
      if (pressed & 0x8000 != 0) {
        for (final candidate in _candidates(includeClipped: true)) {
          final search = _searchFor(candidate);
          if (search != null) {
            _showFocus();
            candidate.requestFocus();
            _openSearch(search);
            break;
          }
        }
      }
      final lt = (state['lt'] as int?) ?? 0;
      final rt = (state['rt'] as int?) ?? 0;
      final volumeDirection = lt >= 64 && rt < 64
          ? -1
          : rt >= 64 && lt < 64
          ? 1
          : 0;
      if (volumeDirection != 0 &&
          (volumeDirection != _volumeDirection ||
              now.isAfter(_nextVolumeRepeat))) {
        widget.onCommand(
          volumeDirection < 0
              ? DesktopCommand.volumeDown
              : DesktopCommand.volumeUp,
        );
        _nextVolumeRepeat = now.add(const Duration(milliseconds: 200));
      }
      _volumeDirection = volumeDirection;
      if (pressed & 0x2000 != 0) widget.onCommand(DesktopCommand.back);
      if (pressed & 0x0100 != 0) widget.onCommand(DesktopCommand.previous);
      if (pressed & 0x0200 != 0) widget.onCommand(DesktopCommand.next);
    } on PlatformException {
      // A window may be tearing down while a poll is in flight.
    } on MissingPluginException {
      _timer?.cancel();
    } finally {
      _polling = false;
    }
  }

  Element? _searchFor(FocusNode node) {
    final context = node.context;
    if (context == null) return null;
    Element? result;
    context.visitAncestorElements((element) {
      if (element.widget is AppSearchField) {
        result = element;
        return false;
      }
      return true;
    });
    if (result != null) return result;
    void visit(Element element) {
      if (result != null) return;
      if (element.widget is AppSearchField) {
        result = element;
      } else {
        element.visitChildElements(visit);
      }
    }

    context.visitChildElements(visit);
    return result;
  }

  void _openSearch(Element element) {
    final search = element.widget as AppSearchField;
    search.focusNode?.requestFocus();
    showGamepadKeyboard(element, search);
  }

  // Focus traversal groups in nested Navigators otherwise trap directional
  // movement inside the current page, away from the rail and player.
  Iterable<FocusNode> _candidates({bool includeClipped = false}) sync* {
    final surface = _surface.currentContext?.findRenderObject();
    if (surface is! RenderBox || !surface.hasSize) return;
    final viewport = surface.localToGlobal(Offset.zero) & surface.size;
    for (final node in FocusManager.instance.rootScope.descendants) {
      if (node is FocusScopeNode || !node.canRequestFocus || node.skipTraversal)
        continue;
      final context = node.context;
      if (context == null || !context.mounted) continue;
      // A retained route can still paint and own focus during transitions or
      // under a non-opaque route; it is not the active page.
      var route = ModalRoute.of(context);
      var routeVisible = true;
      while (route != null) {
        if (!route.isCurrent) {
          routeVisible = false;
          break;
        }
        final navigatorContext = route.navigator?.context;
        route = navigatorContext == null
            ? null
            : ModalRoute.of(navigatorContext);
      }
      if (!routeVisible) continue;
      var excluded = false;
      context.visitAncestorElements((element) {
        if (element is StatefulElement &&
            element.state is _GamepadTargetState &&
            (element.state as _GamepadTargetState)._node != node) {
          excluded = true;
          return false;
        }
        if (element.widget is TickerMode &&
            !(element.widget as TickerMode).enabled) {
          excluded = true;
          return false;
        }
        final render = element.widget is IgnorePointer
            ? element.findRenderObject()
            : null;
        if ((render is RenderIgnorePointer && render.ignoring) ||
            element.widget is Opacity &&
                (element.widget as Opacity).opacity == 0 ||
            element.widget is GamepadExclude ||
            (element.widget is Offstage &&
                (element.widget as Offstage).offstage)) {
          excluded = true;
          return false;
        }
        return true;
      });
      if (excluded) continue;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      // Reject controls hidden behind scroll clips (including collapsed headers).
      var visible = rect;
      RenderObject child = box;
      RenderObject? parent = child.parent;
      while (parent != null && !visible.isEmpty) {
        final clip = parent.describeApproximatePaintClip(child);
        if (clip != null && parent is RenderBox && parent.hasSize) {
          final origin = parent.localToGlobal(Offset.zero);
          visible = visible.intersect(clip.shift(origin));
        }
        child = parent;
        parent = parent.parent;
      }
      if (!includeClipped && visible.isEmpty) continue;
      if ((!includeClipped &&
              !rect.overlaps(viewport.inflate(viewport.height * .5))) ||
          rect.isEmpty ||
          (rect.width > viewport.width * .7 &&
              rect.height > viewport.height * .35))
        continue;
      yield node;
    }
  }

  Rect _rect(FocusNode node) {
    final box = node.context!.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _showFocus() {
    if (!_active) setState(() => _active = true);
  }

  GamepadRegion? _region(FocusNode node) {
    final context = node.context;
    if (context == null) return null;
    final zone = context.getInheritedWidgetOfExactType<GamepadZone>()?.zone;
    if (zone != null) return zone;
    // Details pushed inside the active tab share its content area, while the
    // rail and player live outside that nested Navigator and keep their zones.
    final activeNavigator = ShellNavigationService.activeTabNavigator();
    if (activeNavigator != null &&
        Navigator.maybeOf(context) == activeNavigator) {
      return GamepadRegion.home;
    }
    return null;
  }

  GamepadShelf? _shelf(FocusNode node) =>
      node.context?.getInheritedWidgetOfExactType<GamepadShelf>();

  GamepadRecentRow? _recentRow(FocusNode node) =>
      node.context?.getInheritedWidgetOfExactType<GamepadRecentRow>();

  bool _isSecondary(FocusNode node) =>
      node.context?.getInheritedWidgetOfExactType<GamepadSecondary>() != null;

  void _move(
    TraversalDirection direction, {
    Rect? previousRect,
    GamepadRegion? previousRegion,
    GamepadShelf? previousShelf,
    bool afterScroll = false,
  }) {
    final candidates = _candidates().toList();
    if (candidates.isEmpty) return;
    final focused = FocusManager.instance.primaryFocus;
    // An activated target may transfer Flutter focus to an editable descendant.
    // Navigate from its enclosing controller target instead of restarting at
    // the first candidate (which may be the sidebar).
    final enclosingTarget = focused?.context
        ?.findAncestorStateOfType<_GamepadTargetState>()
        ?._node;
    final current = candidates.contains(focused)
        ? focused
        : candidates.contains(enclosingTarget)
        ? enclosingTarget
        : focused;
    // Prefer an explicitly declared entry only when it is a visible,
    // eligible candidate in the active content. Other tabs use geometry.
    if (previousRect == null &&
        direction == TraversalDirection.right &&
        current != null &&
        _region(current) == GamepadRegion.sidebar) {
      final navigator = ShellNavigationService.activeTabNavigator();
      for (final candidate in candidates) {
        final target = candidate.context
            ?.findAncestorStateOfType<_GamepadTargetState>();
        if (target != null &&
            target.widget.entryPoint &&
            target._node == candidate &&
            navigator != null &&
            Navigator.maybeOf(target.context) == navigator) {
          candidate.requestFocus();
          Scrollable.ensureVisible(
            target.context,
            duration: const Duration(milliseconds: 150),
          );
          return;
        }
      }
    }
    if (previousRect == null && !candidates.contains(current)) {
      // A newly mounted tab can take focus as a scope. If the sidebar remains
      // available, Right enters the active content instead of first focusing
      // an unrelated control in the rail. Dialogs exclude the covered rail.
      if (direction == TraversalDirection.right &&
          candidates.any((node) => _region(node) == GamepadRegion.sidebar)) {
        final content = candidates
            .where((node) => _region(node) == GamepadRegion.home)
            .toList();
        if (content.isNotEmpty) {
          final preferred = content.where((node) {
            final target = node.context
                ?.findAncestorStateOfType<_GamepadTargetState>();
            return target != null &&
                target._node == node &&
                target.widget.entryPoint;
          }).firstOrNull;
          (preferred ?? content.first).requestFocus();
          return;
        }
      }
      candidates.first.requestFocus();
      return;
    }
    final origin = previousRect ?? _rect(current!);
    final region =
        previousRegion ?? (current == null ? null : _region(current));
    final shelf = previousShelf ?? (current == null ? null : _shelf(current));
    final horizontal =
        direction == TraversalDirection.left ||
        direction == TraversalDirection.right;
    FocusNode? best;
    var bestScore = double.infinity;
    for (final node in candidates) {
      if (node == current) continue;
      final row = _recentRow(node);
      final currentRow = current == null ? null : _recentRow(current);
      if (currentRow != null &&
          direction == TraversalDirection.right &&
          (!identical(row, currentRow) || !_isSecondary(node))) {
        continue;
      }
      if (_isSecondary(node) &&
          !(direction == TraversalDirection.right &&
              row != null &&
              identical(row, currentRow))) {
        continue;
      }
      if (current != null &&
          _isSecondary(current) &&
          direction == TraversalDirection.left &&
          !identical(row, currentRow)) {
        continue;
      }
      final nodeRegion = _region(node);
      if (region == GamepadRegion.home && nodeRegion != GamepadRegion.home)
        continue;
      if (region == GamepadRegion.sidebar &&
          direction == TraversalDirection.right &&
          nodeRegion != GamepadRegion.home)
        continue;
      if (region == GamepadRegion.player &&
          direction == TraversalDirection.up &&
          candidates.any(
            (candidate) => _region(candidate) == GamepadRegion.home,
          ) &&
          nodeRegion != GamepadRegion.home) {
        continue;
      }
      if (shelf != null && horizontal && _shelf(node) != shelf) continue;
      final candidate = _rect(node);
      final delta = candidate.center - origin.center;
      final major = switch (direction) {
        TraversalDirection.up => -delta.dy,
        TraversalDirection.down => delta.dy,
        TraversalDirection.left => -delta.dx,
        TraversalDirection.right => delta.dx,
      };
      if (major <= 1) continue;
      final vertical =
          direction == TraversalDirection.up ||
          direction == TraversalDirection.down;
      final minor = vertical
          ? math.max(
              0.0,
              math.max(
                origin.left - candidate.right,
                candidate.left - origin.right,
              ),
            )
          : math.max(
              0.0,
              math.max(
                origin.top - candidate.bottom,
                candidate.top - origin.bottom,
              ),
            );
      final score = major + minor * 4;
      if (score < bestScore) {
        best = node;
        bestScore = score;
      }
    }
    if (best == null &&
        !afterScroll &&
        current?.context != null &&
        region == GamepadRegion.home) {
      final position = horizontal
          ? shelf?.controller.positions.firstOrNull
          : Scrollable.maybeOf(
              current!.context!,
              axis: Axis.vertical,
            )?.position;
      if (position != null && position.hasContentDimensions) {
        final forward =
            direction == TraversalDirection.down ||
            direction == TraversalDirection.right;
        final offset =
            (position.pixels +
                    (forward ? 1 : -1) * position.viewportDimension * .65)
                .clamp(position.minScrollExtent, position.maxScrollExtent);
        if ((offset - position.pixels).abs() > 1) {
          position
              .animateTo(
                offset,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
              )
              .then((_) {
                if (mounted)
                  _move(
                    direction,
                    previousRect: origin,
                    previousRegion: region,
                    previousShelf: shelf,
                    afterScroll: true,
                  );
              });
          return;
        }
      }
    }
    // Leave the home content only after the current shelf has reached its
    // leading edge; otherwise Left must keep navigating or scrolling that shelf.
    if (best == null &&
        region == GamepadRegion.home &&
        direction == TraversalDirection.left) {
      final positions = shelf?.controller.positions;
      final position = positions == null || positions.isEmpty
          ? null
          : positions.first;
      if (position == null ||
          (position.hasContentDimensions && position.extentBefore <= 1)) {
        for (final node in candidates.where(
          (item) => _region(item) == GamepadRegion.sidebar,
        )) {
          final rect = _rect(node);
          final distance = (rect.center.dy - origin.center.dy).abs();
          if (distance < bestScore) {
            best = node;
            bestScore = distance;
          }
        }
      }
    }
    if (best == null &&
        region == GamepadRegion.home &&
        direction == TraversalDirection.down &&
        current?.context != null) {
      final position = Scrollable.maybeOf(
        current!.context!,
        axis: Axis.vertical,
      )?.position;
      if (position == null ||
          (position.hasContentDimensions && position.extentAfter <= 1)) {
        for (final node in candidates.where(
          (item) => _region(item) == GamepadRegion.player,
        )) {
          final candidate = _rect(node);
          final score = (candidate.center - origin.center).distanceSquared;
          if (score < bestScore) {
            best = node;
            bestScore = score;
          }
        }
      }
    }
    if (best == null) return;
    best.requestFocus();
    final target = best.context;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 150),
        alignmentPolicy:
            direction == TraversalDirection.up ||
                direction == TraversalDirection.left
            ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
            : ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    }
  }

  Rect? _focusRect() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null || !_candidates().contains(focus)) return null;
    final box = focus.context?.findRenderObject();
    final surface = _surface.currentContext?.findRenderObject();
    if (box is! RenderBox ||
        surface is! RenderBox ||
        !box.attached ||
        !surface.attached ||
        !box.hasSize) {
      return null;
    }
    final offset =
        box.localToGlobal(Offset.zero) - surface.localToGlobal(Offset.zero);
    return offset & box.size;
  }

  @override
  Widget build(BuildContext context) {
    final rect = _active ? _focusRect() : null;
    return Listener(
      onPointerDown: (_) {
        if (_active) setState(() => _active = false);
      },
      child: Stack(
        key: _surface,
        fit: StackFit.expand,
        children: [
          widget.child,
          if (rect != null && rect.width > 0 && rect.height > 0)
            Positioned.fromRect(
              rect: rect.inflate(3),
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: 3,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Keeps secondary copy-only rows out of controller navigation.
class GamepadExclude extends StatelessWidget {
  const GamepadExclude({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

/// A selectable controller target whose action is separate from focus.
class GamepadTarget extends StatefulWidget {
  const GamepadTarget({
    super.key,
    required this.onActivate,
    required this.child,
    this.entryPoint = false,
  });
  final VoidCallback onActivate;
  final Widget child;
  final bool entryPoint;
  @override
  State<GamepadTarget> createState() => _GamepadTargetState();
}

class _GamepadTargetState extends State<GamepadTarget> {
  final FocusNode _node = FocusNode(debugLabel: 'GamepadTarget');

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Actions(
    actions: <Type, Action<Intent>>{
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) {
          widget.onActivate();
          return null;
        },
      ),
    },
    child: Focus(focusNode: _node, child: widget.child),
  );
}

/// Explicit controller regions in the desktop shell.
enum GamepadRegion { sidebar, home, player }

class GamepadZone extends InheritedWidget {
  const GamepadZone({super.key, required this.zone, required super.child});
  final GamepadRegion zone;
  @override
  bool updateShouldNotify(GamepadZone oldWidget) => zone != oldWidget.zone;
}

/// Associates a horizontal shelf with its scroll position.
class GamepadShelf extends InheritedWidget {
  const GamepadShelf({
    super.key,
    required this.controller,
    required super.child,
  });
  final ScrollController controller;
  @override
  bool updateShouldNotify(GamepadShelf oldWidget) =>
      controller != oldWidget.controller;
}

/// Groups a recent item with its optional secondary action.
class GamepadRecentRow extends InheritedWidget {
  const GamepadRecentRow({super.key, required super.child});
  @override
  bool updateShouldNotify(GamepadRecentRow oldWidget) => false;
}

class GamepadSecondary extends InheritedWidget {
  const GamepadSecondary({super.key, required super.child});
  @override
  bool updateShouldNotify(GamepadSecondary oldWidget) => false;
}
