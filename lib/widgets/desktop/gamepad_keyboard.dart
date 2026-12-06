import 'package:flutter/material.dart';
import 'package:spotiflac/widgets/app_search_field.dart';

/// Edits the original controller so each screen keeps its own search behavior.
Future<void> showGamepadKeyboard(BuildContext context, AppSearchField search) {
  return showDialog<void>(
    context: context,
    builder: (_) => _GamepadKeyboard(search: search),
  );
}

class _GamepadKeyboard extends StatefulWidget {
  const _GamepadKeyboard({required this.search});
  final AppSearchField search;

  @override
  State<_GamepadKeyboard> createState() => _GamepadKeyboardState();
}

class _GamepadKeyboardState extends State<_GamepadKeyboard> {
  bool _uppercase = false;

  void _edit(String text, {bool backspace = false}) {
    final controller = widget.search.controller;
    final value = controller.value;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    var start = selection.start;
    final end = selection.end;
    if (backspace && start == end && start > 0) {
      // Delete an entire grapheme, including accented letters and emoji.
      start -= value.text.substring(0, start).characters.last.length;
    }
    final next = value.text.replaceRange(start, end, text);
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + text.length),
    );
    widget.search.onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final keys = "1234567890azertyuiopqsdfghjklmwxcvbnéèàçù'-_./@".split('');
    return AlertDialog(
      title: Text(widget.search.hintText),
      content: SizedBox(
        width: 680,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: widget.search.controller,
              builder: (_, value, _) => Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(value.text.isEmpty ? ' ' : value.text),
              ),
            ),
            const SizedBox(height: 12),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 10,
              childAspectRatio: 1.35,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              children: [
                for (var i = 0; i < keys.length; i++)
                  FilledButton.tonal(
                    autofocus: i == 0,
                    onPressed: () =>
                        _edit(_uppercase ? keys[i].toUpperCase() : keys[i]),
                    style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                    child: Text(_uppercase ? keys[i].toUpperCase() : keys[i]),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: 'Majuscules',
                  onPressed: () => setState(() => _uppercase = !_uppercase),
                  icon: Icon(
                    _uppercase ? Icons.keyboard_capslock : Icons.arrow_upward,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: () => _edit(' '),
                    child: const Text('Espace'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Effacer',
                  onPressed: () => _edit('', backspace: true),
                  icon: const Icon(Icons.backspace_outlined),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
        FilledButton(
          onPressed: () {
            final text = widget.search.controller.text;
            Navigator.pop(context);
            widget.search.onSubmitted?.call(text);
          },
          child: const Text('Rechercher'),
        ),
      ],
    );
  }
}
