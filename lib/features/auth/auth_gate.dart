import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/home_shell.dart';
import '../../data/repositories/profile_repository.dart';
import '../../data/repositories/recurring_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import '../setup/setup_page.dart';
import 'login_page.dart';

/// Shows the login screen until someone is signed in, then loads that user's
/// data from the database. A new user sees the setup screen once, then the app.
/// The session is saved on the phone, so the user stays logged in.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = snapshot.data?.session ?? auth.currentSession;
        return session == null
            ? const LoginPage()
            : _DataLoader(key: ValueKey(session.user.id));
      },
    );
  }
}

class _DataLoader extends StatefulWidget {
  const _DataLoader({super.key});

  @override
  State<_DataLoader> createState() => _DataLoaderState();
}

class _DataLoaderState extends State<_DataLoader> {
  late Future<void> _future = _load();

  Future<void> _load() async {
    await ProfileRepository.instance.load();
    await TransactionRepository.instance.load();
    await RecurringRepository.instance.load();
    // Record any monthly payments that fell due since the app was last opened.
    await RecurringRepository.instance.postDue();
  }

  @override
  void dispose() {
    // Logged out: drop the previous user's data from memory.
    ProfileRepository.instance.clear();
    TransactionRepository.instance.clear();
    RecurringRepository.instance.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Could not load your data', style: TextStyle(fontSize: 18)),
                    const SizedBox(height: 8),
                    Text('${snapshot.error}', textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => setState(() => _future = _load()),
                      child: const Text('Try again'),
                    ),
                    TextButton(
                      onPressed: () => Supabase.instance.client.auth.signOut(),
                      child: const Text('Log out'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return ListenableBuilder(
          listenable: ProfileRepository.instance,
          builder: (context, _) =>
              ProfileRepository.instance.needsSetup ? const SetupPage() : const HomeShell(),
        );
      },
    );
  }
}