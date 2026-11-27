import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/game_screen.dart';
import 'screens/home_screen.dart';
import 'state/game_client.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: AppTheme.paper,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const KaralamaApp());
}

class KaralamaApp extends StatefulWidget {
  const KaralamaApp({super.key});

  @override
  State<KaralamaApp> createState() => _KaralamaAppState();
}

class _KaralamaAppState extends State<KaralamaApp> {
  final GameClient _client = GameClient();

  @override
  void dispose() {
    _client.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Karalama',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: Scaffold(
        backgroundColor: AppTheme.paper,
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          child: Center(
            // index.html `.app { max-width: 430px; margin: 0 auto; }` ile birebir!
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Stack(
                children: [
                  ListenableBuilder(
                    listenable: _client,
                    builder: (context, _) {
                      return _client.isInRoom
                          ? GameScreen(client: _client)
                          : HomeScreen(client: _client);
                    },
                  ),

                  // Küresel Koyu Bildirim Kutusu (#toast)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 84,
                    child: IgnorePointer(
                      child: ValueListenableBuilder<String?>(
                        valueListenable: _client.toastMessage,
                        builder: (context, text, _) {
                          final visible = text != null && text.isNotEmpty;
                          return AnimatedSlide(
                            duration: const Duration(milliseconds: 180),
                            offset: visible ? Offset.zero : const Offset(0, 0.4),
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 180),
                              opacity: visible ? 1.0 : 0.0,
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.ink,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    text ?? '',
                                    style: const TextStyle(
                                      color: AppTheme.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
