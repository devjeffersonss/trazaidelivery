import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'services/app_services.dart';
import 'services/push_notification_service.dart';
import 'splash_page.dart';
import 'theme/app_motion.dart';
import 'widgets/liquid_glass_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(AppTheme.darkHeaderOverlayStyle);
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  StreamSubscription<ForegroundPushNotice>? _pushSub;
  Timer? _bannerTimer;
  ForegroundPushNotice? _activeNotice;

  @override
  void initState() {
    super.initState();
    _pushSub = AppServices.push.foregroundNotices.listen((notice) {
      if (!mounted) return;
      _bannerTimer?.cancel();
      setState(() => _activeNotice = notice);
      _bannerTimer = Timer(const Duration(seconds: 5), () {
        if (mounted) setState(() => _activeNotice = null);
      });
    });
  }

  @override
  void dispose() {
    _pushSub?.cancel();
    _bannerTimer?.cancel();
    super.dispose();
  }

  void _dismissNotice() {
    _bannerTimer?.cancel();
    if (mounted) setState(() => _activeNotice = null);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([AppServices.theme, AppServices.i18n]),
      builder: (context, _) {
        return MaterialApp(
          title: 'TrazAi',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: AppServices.theme.current,
          builder: (context, child) {
            final notice = _activeNotice;
            return Stack(
              children: [
                ?child,
                if (notice != null)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: SafeArea(
                      bottom: false,
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: AppLiquidGlassSurface(
                              key: const Key('foreground_push_banner'),
                              useBackdropBlur: true,
                              blurSigma: 22,
                              borderRadius: 18,
                              highlighted: true,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: AppPalette.crimson
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      Icons.notifications_active_rounded,
                                      color: AppPalette.crimson,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          notice.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppPalette.inkOf(context),
                                          ),
                                        ),
                                        if (notice.body.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            notice.body,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color:
                                                  AppPalette.mutedOf(context),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: _dismissNotice,
                                    visualDensity: VisualDensity.compact,
                                    icon: Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      color: AppPalette.mutedOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
          home: const SplashPage(),
        );
      },
    );
  }
}
