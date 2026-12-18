import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/api/error_text.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/models.dart';
import '../../core/widgets/common.dart';
import 'pin_pad.dart';

class PinScreen extends ConsumerStatefulWidget {
  const PinScreen({super.key, required this.driver});

  final Driver driver;

  @override
  ConsumerState<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends ConsumerState<PinScreen> {
  String _pin = '';
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_pin.length < 4) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .signInWithPin(widget.driver, _pin);
      // The router moves on to the home screen.
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _pin = '';
        _error = e is ApiException && e.code == 'INVALID_CREDENTIALS'
            ? 'Wrong PIN. Try again.'
            : errorText(e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SignInFrame(
      title: widget.driver.name,
      subtitle: 'Enter your PIN.',
      onBack: () => context.canPop() ? context.pop() : context.go('/drivers'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) MessageBox(_error!),
          PinPad(
            length: _pin.length,
            enabled: !_busy,
            onDigit: (d) => setState(() => _pin += d),
            onDelete: () => setState(
              () =>
                  _pin = _pin.isEmpty ? '' : _pin.substring(0, _pin.length - 1),
            ),
          ),
          const SizedBox(height: 24),
          BusyButton(
            label: 'Sign in',
            busy: _busy,
            onPressed: _pin.length >= 4 ? _submit : null,
          ),
        ],
      ),
    );
  }
}
