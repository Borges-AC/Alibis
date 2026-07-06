import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:camera/camera.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'firebase_options.dart';
import 'screens/login_screen.dart';
import 'screens/signup_screen.dart';
import 'screens/home_screen.dart';
import 'screens/emergency_screen.dart';
import 'screens/camera_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/customization_screen.dart';
import 'screens/video_gallery_screen.dart';
import 'services/notification_service.dart';

// Lista global de câmeras disponíveis
List<CameraDescription> cameras = [];

final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.system);
final ValueNotifier<Color> colorNotifier = ValueNotifier(const Color(0xFF074E74));

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  try {
    // Inicializa o Firebase
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    // Inicializa as câmeras antes de rodar o app
    cameras = await availableCameras();
    
    // Inicializa o serviço de notificações em segundo plano (sem travar a abertura do app)
    NotificationService.initialize();
  } catch (e) {
    debugPrint('Erro na inicialização: $e');
  }

  // Trava a orientação em modo retrato
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
  ));

  runApp(const MyApp());
}

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, currentMode, _) {
        return ValueListenableBuilder<Color>(
          valueListenable: colorNotifier,
          builder: (context, currentColor, _) {
            return MaterialApp(
              title: 'Alibis',
              navigatorKey: navigatorKey,
              debugShowCheckedModeBanner: false,
              themeMode: currentMode,
              theme: ThemeData(
                useMaterial3: true,
                colorScheme: ColorScheme.fromSeed(
                  seedColor: currentColor,
                  brightness: Brightness.light,
                ).copyWith(
                  surface: const Color(0xFFEEF9FF),
                  surfaceContainer: const Color(0xFFBEE8FF),
                ),
                textTheme: GoogleFonts.interTextTheme(),
              ),
              darkTheme: ThemeData(
                useMaterial3: true,
                colorScheme: ColorScheme.fromSeed(
                  seedColor: currentColor,
                  brightness: Brightness.dark,
                ).copyWith(
                  surface: const Color(0xFF0A1218),
                  surfaceContainer: const Color(0xFF16252E),
                ),
                textTheme: GoogleFonts.interTextTheme(ThemeData.dark().textTheme),
              ),
              home: const AuthWrapper(),
              routes: {
                '/login': (context) => const LoginScreen(),
                '/signup': (context) => const SignupScreen(),
                '/home': (context) => const HomeScreen(),
                '/emergency': (context) => const EmergencyScreen(),
                '/camera': (context) => const CameraScreen(),
                '/settings': (context) => const SettingsScreen(),
                '/customization': (context) => const CustomizationScreen(),
                '/video_gallery': (context) => const VideoGalleryScreen(),
              },
            );
          },
        );
      },
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  late Stream<User?> _authStateStream;

  @override
  void initState() {
    super.initState();
    _authStateStream = FirebaseAuth.instance.authStateChanges();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authStateStream,
      builder: (context, snapshot) {
        // Se estiver esperando o primeiro valor
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        // Se estiver logado
        if (snapshot.hasData) {
          return const HomeScreen();
        }
        // Se estiver deslogado
        return const LoginScreen();
      },
    );
  }
}
