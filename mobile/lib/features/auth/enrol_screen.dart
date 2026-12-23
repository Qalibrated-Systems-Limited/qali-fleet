import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/error_text.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/enrolment_code.dart';
import '../../core/widgets/common.dart';

/// Registers a shared phone with the one-time code from the web.
class EnrolScreen extends ConsumerStatefulWidget {
  const EnrolScreen({super.key});

  @override
  ConsumerState<EnrolScreen> createState() => _EnrolScreenState();
}

class _EnrolScreenState extends ConsumerState<EnrolScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (normaliseEnrolmentCode(_code.text) == null) {
      setState(
        () => _error = 'A code has 10 letters and numbers, like 7K3QD-M9X2P.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).enrol(_code.text);
      // The router moves on to the driver list.
    } on Object catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SignInFrame(
      title: 'Register company phone',
      subtitle:
          'The office registers this phone on the QaliFleet office pages and gives you a code. '
          'It works once, within 24 hours.',
      onBack: () => context.go('/welcome'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) MessageBox(_error!),
          TextField(
            controller: _code,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\- ]')),
              LengthLimitingTextInputFormatter(13),
            ],
            style: const TextStyle(
              fontSize: 24,
              letterSpacing: 3,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
            decoration: const InputDecoration(
              hintText: '7K3QD-M9X2P',
              labelText: 'Code',
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 20),
          BusyButton(label: 'Register phone', busy: _busy, onPressed: _submit),
        ],
      ),
    );
  }
}
