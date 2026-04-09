import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'core/theme/app_theme.dart';
import 'core/router.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  await initializeDateFormatting('tr', null);

  runApp(
    const ProviderScope(
      child: AppYorum(),
    ),
  );
}

class AppYorum extends StatelessWidget {
  const AppYorum({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'AppYorum - İlan ver, yorumla, para kazan',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      routerConfig: router,
    );
  }
}
