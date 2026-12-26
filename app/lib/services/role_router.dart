import 'package:material_ui/material_ui.dart';

import '../homePage.dart';
import '../motoboy_shell_page.dart';
import '../partner_approval_gate.dart';
import '../restaurant_shell_page.dart';
import '../widgets/platform_live_widgets.dart';
import 'app_services.dart';
import 'auth_service.dart';
import 'firestore_service.dart';

Future<Widget> resolveHomeForUser(AuthUser user) async {
  if (user.isAnonymous) {
    return const PlatformLiveGate(child: HomePage());
  }
  UserProfile? profile;
  try {
    profile = await AppServices.firestore.getUserProfile(user.uid);
    if (profile != null) {
      AppServices.region.setFromCode(profile.countryCode);
    }
    final role = profile?.accountType ?? 'cliente';
    // Inicializa Push Notifications (FCM) em segundo plano sem bloquear navegação
    AppServices.push.initializeForUser(uid: user.uid, role: role);

    if (profile?.isRestaurant == true) {
      return PlatformLiveGate(
        child: PartnerApprovalGate(
          roleLabel: 'Estabelecimento',
          initialProfile: profile,
          child: const RestaurantShellPage(),
        ),
      );
    }
    if (profile?.isMotoboy == true) {
      return PlatformLiveGate(
        child: PartnerApprovalGate(
          roleLabel: 'Motoboy',
          initialProfile: profile,
          child: const MotoboyShellPage(),
        ),
      );
    }
  } catch (_) {
    // Fallback para tela de cliente caso o perfil esteja indisponível.
  }
  return PlatformLiveGate(
    child: PartnerApprovalGate(
      roleLabel: 'Cliente',
      initialProfile: profile,
      child: const HomePage(),
    ),
  );
}
