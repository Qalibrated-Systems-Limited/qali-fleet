import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// A large number pad for gloved or dusty hands. Shows one dot per digit.
class PinPad extends StatelessWidget {
  const PinPad({
    super.key,
    required this.length,
    required this.onDigit,
    required this.onDelete,
    this.maxLength = 6,
    this.enabled = true,
  });

  final int length;
  final int maxLength;
  final bool enabled;
  final ValueChanged<String> onDigit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Semantics(
          label: '$length digits entered',
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < maxLength; i++)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 7),
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < length ? Brand.black : Colors.transparent,
                    border: Border.all(
                      color: i < length ? Brand.black : Brand.muted,
                      width: 1.5,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
          ['', '0', '<'],
        ])
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [for (final key in row) _key(key)],
          ),
      ],
    );
  }

  Widget _key(String key) {
    if (key.isEmpty) return const SizedBox(width: 80, height: 72);
    final isDelete = key == '<';
    return SizedBox(
      width: 80,
      height: 72,
      child: TextButton(
        key: ValueKey('pin-key-$key'),
        onPressed: !enabled
            ? null
            : () {
                HapticFeedback.selectionClick();
                if (isDelete) {
                  onDelete();
                } else if (length < maxLength) {
                  onDigit(key);
                }
              },
        style: TextButton.styleFrom(
          foregroundColor: Brand.black,
          shape: const CircleBorder(),
        ),
        child: isDelete
            ? const Icon(Icons.backspace_outlined, semanticLabel: 'Delete')
            : Text(
                key,
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w500,
                ),
              ),
      ),
    );
  }
}
