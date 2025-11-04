import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'core/theme/app_theme.dart';
import 'core/constants/app_constants.dart';
import 'features/shelly_device/screens/splash_screen.dart';
import 'features/shelly_device/services/config_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize port for communication between TaskHandler and UI
  FlutterForegroundTask.initCommunicationPort();
  
  // Initialize configuration service
  final configService = ConfigService();
  await configService.initialize();
  
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appTitle,
      theme: AppTheme.lightTheme,
      home: WithForegroundTask(
        child: const SplashScreen(),
      ),
      debugShowCheckedModeBanner: false,
    );
  }
}
