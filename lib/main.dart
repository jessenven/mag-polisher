import 'package:flutter/material.dart';
import 'package:workmanager/workmanager.dart';
import 'core/theme/app_theme.dart';
import 'core/constants/app_constants.dart';
import 'features/shelly_device/screens/splash_screen.dart';
import 'features/shelly_device/services/config_service.dart';
import 'features/shelly_device/services/background_task_handler.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize configuration service
  final configService = ConfigService();
  await configService.initialize();
  
  // Initialize workmanager for background tasks
  print('🔧 Initializing WorkManager...');
  await Workmanager().initialize(
    callbackDispatcher,
    isInDebugMode: true, // Set to true for debugging - helps with logs
  );
  print('✅ WorkManager initialized');
  
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appTitle,
      theme: AppTheme.lightTheme,
      home: const SplashScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}
