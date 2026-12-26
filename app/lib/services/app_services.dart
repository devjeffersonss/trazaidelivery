import 'auth_service.dart';
import 'backend_api_service.dart';
import 'firestore_service.dart';
import 'i18n_service.dart';
import 'image_picker_service.dart';
import 'location_service.dart';
import 'navigation_service.dart';
import 'order_sound_service.dart';
import 'push_notification_service.dart';
import 'receipt_service.dart';
import 'region_service.dart';
import 'routing_service.dart';
import 'theme_service.dart';

class AppServices {
  AppServices._();

  static AuthService auth = FirebaseAuthService();
  static FirestoreService firestore = CloudFirestoreService();
  static LocationService location = const GeolocatorLocationService();
  static ImagePickerService images = DeviceImagePickerService();
  static ReceiptService receipts = const DefaultReceiptService();
  static OrderSoundService sound = AudioOrderSoundService();
  static PushNotificationService push = FirebasePushNotificationService();
  static ExternalNavigationService navigation = UrlLauncherNavigationService();
  static RegionService region = RegionService();
  static RoutingService routing = OsrmRoutingService();
  static BackendApiService backend = FirebaseBackendApiService();
  static LocalizationService i18n = LocalizationService();
  static ThemeService theme = ThemeService();

  static void resetDefaults() {
    auth = FirebaseAuthService();
    firestore = CloudFirestoreService();
    location = const GeolocatorLocationService();
    images = DeviceImagePickerService();
    receipts = const DefaultReceiptService();
    sound = AudioOrderSoundService();
    push = FirebasePushNotificationService();
    navigation = UrlLauncherNavigationService();
    region = RegionService();
    routing = OsrmRoutingService();
    backend = FirebaseBackendApiService();
    i18n = LocalizationService();
    theme = ThemeService();
  }
}
