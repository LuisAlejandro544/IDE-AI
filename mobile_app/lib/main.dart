// Punto de entrada principal de la aplicación móvil AmberCode IDE.
// Inicializa el puente nativo FFI hacia Rust (`RustLib.init`) cargando `librust_lib_ambercode.so`,
// arranca `IdeController` y monta el tema Apothecary Forge con las 5 pantallas modulares.

import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';

import 'screens/home_shell.dart';
import 'services/ide_controller.dart';
import 'src/rust/frb_generated.dart';
import 'theme/apothecary_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isAndroid) {
    await RustLib.init(
      externalLibrary: ExternalLibrary.open('librust_lib_ambercode.so'),
    );
  } else {
    await RustLib.init();
  }

  final controller = IdeController();
  // Inicialización en segundo plano sin bloquear el primer fotograma.
  controller.initialize();

  runApp(AmberCodeApp(controller: controller));
}

class AmberCodeApp extends StatelessWidget {
  final IdeController controller;

  const AmberCodeApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AmberCode IDE',
      debugShowCheckedModeBanner: false,
      theme: ApothecaryTheme.buildTheme(),
      builder: (context, child) {
        return MaterialUiCompatibilityBridge(
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: HomeShell(controller: controller),
    );
  }
}
