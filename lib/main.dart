import 'package:flutter/material.dart';

import 'app/copy.dart';
import 'app/theme.dart';
import 'data/app_state.dart';
import 'data/models.dart';
import 'data/store.dart';
import 'screens/onboarding_screen.dart';
import 'screens/conversation_screen.dart';
import 'screens/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = await AppState.load(await Store.open());
  runApp(VaaniApp(state: state));
}

class VaaniApp extends StatefulWidget {
  final AppState state;
  final bool useGoogleFonts;
  const VaaniApp({super.key, required this.state, this.useGoogleFonts = true});

  @override
  State<VaaniApp> createState() => _VaaniAppState();
}

class _VaaniAppState extends State<VaaniApp> {
  final _navKey = GlobalKey<NavigatorState>();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    widget.state.onReady = _onReady;
    widget.state.onError = (m) => _messengerKey.currentState?.showSnackBar(SnackBar(content: Text(m), persist: false));
  }

  /// In-app "summary ready" banner for conversations the user left while processing.
  void _onReady(Conversation c) {
    if (!widget.state.notifyWhenReady.remove(c.id)) return;
    _messengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text('Summary ready · ${c.title}'),
        duration: const Duration(seconds: 6),
        persist: false,
        action: SnackBarAction(
          label: 'View',
          onPressed: () =>
              _navKey.currentState?.push(MaterialPageRoute(builder: (_) => ConversationScreen(conversationId: c.id))),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: widget.state,
      child: MaterialApp(
        title: Copy.appName,
        debugShowCheckedModeBanner: false,
        navigatorKey: _navKey,
        scaffoldMessengerKey: _messengerKey,
        theme: buildTheme(useGoogleFonts: widget.useGoogleFonts),
        // Signed out → onboarding; signed in → app. Rebuilds when the account changes.
        home: ListenableBuilder(
          listenable: widget.state,
          builder: (_, _) => widget.state.signedIn ? const Shell() : const OnboardingScreen(),
        ),
      ),
    );
  }
}
