import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'state.dart';
import 'theme.dart';
import 'ui/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  try {
    await AppState.I.init();
  } catch (e) {
    // Veritabanı açılamazsa boş ekran yerine nedeni göster.
    runApp(MaterialApp(
      theme: buildTheme(),
      home: Scaffold(
        body: Center(
          child: Padding(padding: const EdgeInsets.all(32), child: Text('Kayıtlar açılamadı: $e')),
        ),
      ),
    ));
    return;
  }
  runApp(const BilgeApp());
}

class BilgeApp extends StatelessWidget {
  const BilgeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Atlas Perform',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // Takvim ve sistem düğmeleri Türkçe.
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) {
        // Tablet (dikey): içerik okunaklı bir genişlikte ortalanır. Yatay ve tam ekranda sınır yok.
        return ValueListenableBuilder<bool>(
          valueListenable: AppState.I.fullBleed,
          builder: (_, full, __) {
            final mq = MediaQuery.of(context);
            final wide = !full && mq.orientation == Orientation.portrait && mq.size.width > 720;
            if (!wide) return child ?? const SizedBox.shrink();
            return ColoredBox(
              color: C.bg,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: child ?? const SizedBox.shrink(),
                ),
              ),
            );
          },
        );
      },
      home: const HomePage(),
    );
  }
}
