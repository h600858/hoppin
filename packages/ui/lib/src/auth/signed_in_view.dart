import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:domain/domain.dart';

import 'auth_cubit.dart';
import 'auth_texts.dart';

/// Temporary start page after login, until the real screens come in step 9
/// (substitute), 10 (staff) and 11 (admin). Shows who you are logged in as.
class SignedInView extends StatelessWidget {
  const SignedInView({super.key, required this.session, required this.appName});

  final Session session;
  final String appName;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(appName)),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text('Du er logget inn', style: text.displaySmall),
              ),
              const SizedBox(height: 12),
              Text(
                'Du er logget inn som ${roleText(session)}.',
                style: text.bodyLarge,
              ),
              const Spacer(),
              OutlinedButton(
                onPressed: () => context.read<AuthCubit>().signOut(),
                child: const Text('Logg ut'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Admin web for someone who is logged in but not an admin.
class NoAdminAccessView extends StatelessWidget {
  const NoAdminAccessView({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Du har ikke tilgang til admin',
                    style: text.displaySmall,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Admin er for skolens administratorer. Vikarer og ansatte bruker mobilappen.',
                  style: text.bodyLarge,
                ),
                const SizedBox(height: 24),
                OutlinedButton(
                  onPressed: () => context.read<AuthCubit>().signOut(),
                  child: const Text('Logg ut'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
