import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/app_state.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'screens/experiment_detail_screen.dart';
import 'screens/device_screen.dart';
import 'services/api_service.dart';

void main() {
  runApp(const IoTPlatformApp());
}

class IoTPlatformApp extends StatelessWidget {
  const IoTPlatformApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppState()..tryAutoLogin(),
      child: MaterialApp(
        title: '物联网教育实验平台',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF1565C0),
            brightness: Brightness.light,
          ),
          useMaterial3: true,
          appBarTheme: const AppBarTheme(
            centerTitle: true,
            elevation: 0,
          ),
          cardTheme: CardThemeData(
            elevation: 2,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF1565C0),
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        builder: (context, child) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          return LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final textScale = width <= 600 ? 1.0 : 1.0 + (width - 600) / 3000;
              final maxWidth = width <= 600 ? double.infinity : 1400.0;
              return Container(
                color: isDark ? const Color(0xFF121212) : const Color(0xFFF5F5F5),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxWidth),
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        textScaler: TextScaler.linear(textScale.clamp(1.0, 1.4)),
                      ),
                      child: child!,
                    ),
                  ),
                ),
              );
            },
          );
        },
        home: Consumer<AppState>(
          builder: (context, state, _) {
            return state.isLoggedIn ? const HomeScreen() : const LoginScreen();
          },
        ),
        routes: {
          '/experiment-detail': (context) => _buildWithArgs<ExperimentDetailScreen>(
            context, (args) => ExperimentDetailScreen(experiment: args),
          ),
        },
        onGenerateRoute: (settings) {
          if (settings.name?.startsWith('/device-detail/') == true) {
            final deviceId = settings.name!.split('/').last;
            return MaterialPageRoute(
              builder: (_) => DeviceDetailScreen(deviceId: deviceId),
              settings: settings,
            );
          }
          return null;
        },
      ),
    );
  }

  static Widget _buildWithArgs<T extends Widget>(
    BuildContext context,
    Widget Function(dynamic args) builder,
  ) {
    final args = ModalRoute.of(context)?.settings.arguments;
    return builder(args);
  }
}
