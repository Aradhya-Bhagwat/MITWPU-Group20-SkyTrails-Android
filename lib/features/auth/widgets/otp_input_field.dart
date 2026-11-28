import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Multi-digit OTP input widget matching iOS `OTPInputView.swift`.
/// Supports auto-advance, backspace-to-previous, and pasting a full OTP code.
class OtpInputField extends StatefulWidget {
  final int digitCount;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onCompleted;

  const OtpInputField({
    super.key,
    this.digitCount = 6,
    this.onChanged,
    this.onCompleted,
  });

  @override
  State<OtpInputField> createState() => OtpInputFieldState();
}

class OtpInputFieldState extends State<OtpInputField> {
  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _focusNodes;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(widget.digitCount, (_) => TextEditingController());
    _focusNodes = List.generate(widget.digitCount, (index) {
      return FocusNode(
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.backspace &&
              _controllers[index].text.isEmpty &&
              index > 0) {
            _controllers[index - 1].clear();
            _focusNodes[index - 1].requestFocus();
            _notify();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
      );
    });
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  String get text => _controllers.map((c) => c.text).join();

  void clear() {
    for (final c in _controllers) {
      c.clear();
    }
    if (_focusNodes.isNotEmpty) {
      _focusNodes.first.requestFocus();
    }
    _notify();
  }

  void _notify() {
    final current = text;
    widget.onChanged?.call(current);
    if (current.length == widget.digitCount) {
      widget.onCompleted?.call(current);
    }
  }

  void _handleChanged(int index, String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 1) {
      // Handle pasted code across boxes
      var cursor = index;
      for (var i = 0; i < digits.length && cursor < widget.digitCount; i++) {
        _controllers[cursor].text = digits[i];
        cursor++;
      }
      if (cursor < widget.digitCount) {
        _focusNodes[cursor].requestFocus();
      } else {
        _focusNodes.last.unfocus();
      }
      _notify();
      return;
    }

    if (digits.length == 1) {
      _controllers[index].text = digits;
      _controllers[index].selection = const TextSelection.collapsed(offset: 1);
      if (index + 1 < widget.digitCount) {
        _focusNodes[index + 1].requestFocus();
      } else {
        _focusNodes[index].unfocus();
      }
    } else {
      _controllers[index].clear();
    }
    _notify();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final boxColor = isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7);

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(widget.digitCount, (index) {
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: index == widget.digitCount - 1 ? 0 : 8),
            child: AspectRatio(
              aspectRatio: 1,
              child: TextField(
                controller: _controllers[index],
                focusNode: _focusNodes[index],
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                textInputAction: index == widget.digitCount - 1
                    ? TextInputAction.done
                    : TextInputAction.next,
                autofillHints: index == 0 ? const [AutofillHints.oneTimeCode] : null,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: boxColor,
                  counterText: '',
                  contentPadding: EdgeInsets.zero,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (v) => _handleChanged(index, v),
              ),
            ),
          ),
        );
      }),
    );
  }
}
