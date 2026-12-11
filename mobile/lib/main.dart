import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app_state.dart';
import 'pages/home_shell.dart';
import 'pages/login_page.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  await appState.init();
  runApp(const SmartTpsApp());
}

class SmartTpsApp extends StatelessWidget {
  const SmartTpsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final user = appState.user;
        return MaterialApp(
          title: 'SMART-TPS',
          debugShowCheckedModeBanner: false,
          navigatorKey: navigatorKey,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: appState.themeMode,
          // Belum login: halaman masuk. Sudah login: menu utama sesuai peran.
          home: user == null ? const LoginPage() : HomeShell(key: ValueKey(user.username), user: user),
        );
      },
    );
  }
}
