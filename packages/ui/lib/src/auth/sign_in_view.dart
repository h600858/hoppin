import 'package:domain/domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'auth_cubit.dart';
import 'auth_state.dart';
import 'auth_texts.dart';

/// The login, shared by the mobile app and admin web: phone number, code,
/// and what happens when the number is not registered (design: Login.html).
/// Draws the AuthCubit's state; SignedIn is handled by the router.
class SignInView extends StatelessWidget {
  const SignInView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: BlocBuilder<AuthCubit, AuthState>(
                builder:
                    (context, state) => switch (state) {
                      // The same step widget stays while it is busy, so what
                      // the person typed is still there after an error.
                      SignedOut(:final error) => _PhoneStep(error: error),
                      SendingCode() => const _PhoneStep(busy: true),
                      CodeSent(:final request, :final error) => _CodeStep(
                        phoneNumber: request.phoneNumber,
                        error: error,
                      ),
                      VerifyingCode(:final request) => _CodeStep(
                        phoneNumber: request.phoneNumber,
                        busy: true,
                      ),
                      NotLinked(:final reason) => _Refused(
                        text: refusalText(reason),
                      ),
                      AuthChecking() ||
                      Linking() => const _Busy(text: 'Logger inn'),
                      // The router takes over from here.
                      SignedIn() => const SizedBox.shrink(),
                    },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Innhopp', style: text.titleLarge),
        const SizedBox(height: 24),
        Semantics(header: true, child: Text(title, style: text.displaySmall)),
        const SizedBox(height: 12),
        Text(body, style: text.bodyLarge),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _PhoneStep extends StatefulWidget {
  const _PhoneStep({this.error, this.busy = false});

  final AuthFailureCode? error;
  final bool busy;

  @override
  State<_PhoneStep> createState() => _PhoneStepState();
}

class _PhoneStepState extends State<_PhoneStep> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _send() => context.read<AuthCubit>().sendCode(_controller.text);

  @override
  Widget build(BuildContext context) {
    final error = widget.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading(
          title: 'Logg inn med telefonnummeret ditt',
          body:
              'Vi sender deg en kode på SMS. Bruk samme nummer som skolen har registrert på deg.',
        ),
        TextField(
          controller: _controller,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          textInputAction: TextInputAction.done,
          enabled: !widget.busy,
          onSubmitted: (_) => _send(),
          decoration: InputDecoration(
            labelText: 'Mobilnummer',
            hintText: '412 34 567',
            helperText: 'Norske numre trenger ikke +47.',
            errorText: error == null ? null : failureText(error),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: widget.busy ? null : _send,
          child: Text(widget.busy ? 'Sender kode' : 'Send kode'),
        ),
        const SizedBox(height: 16),
        Text(
          'Er du ikke registrert? Ta kontakt med skolen.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }
}

class _CodeStep extends StatefulWidget {
  const _CodeStep({required this.phoneNumber, this.error, this.busy = false});

  final String phoneNumber;
  final AuthFailureCode? error;
  final bool busy;

  @override
  State<_CodeStep> createState() => _CodeStepState();
}

class _CodeStepState extends State<_CodeStep> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _verify() => context.read<AuthCubit>().verifyCode(_controller.text);

  @override
  Widget build(BuildContext context) {
    final error = widget.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(
          title: 'Skriv inn koden',
          body: 'Vi har sendt en kode på SMS til ${widget.phoneNumber}.',
        ),
        TextField(
          controller: _controller,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textInputAction: TextInputAction.done,
          enabled: !widget.busy,
          onSubmitted: (_) => _verify(),
          decoration: InputDecoration(
            labelText: 'Kode',
            errorText: error == null ? null : failureText(error),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: widget.busy ? null : _verify,
          child: Text(widget.busy ? 'Logger inn' : 'Logg inn'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed:
              widget.busy
                  ? null
                  : () => context.read<AuthCubit>().changeNumber(),
          child: const Text('Bruk et annet nummer'),
        ),
      ],
    );
  }
}

class _Refused extends StatelessWidget {
  const _Refused({required this.text});

  final ({String title, String body}) text;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(title: text.title, body: text.body),
        OutlinedButton(
          onPressed: () => context.read<AuthCubit>().changeNumber(),
          child: const Text('Prøv et annet nummer'),
        ),
      ],
    );
  }
}

class _Busy extends StatelessWidget {
  const _Busy({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: text,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(text, style: Theme.of(context).textTheme.bodyLarge),
        ],
      ),
    );
  }
}
