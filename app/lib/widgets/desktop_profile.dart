import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../theme/app_motion.dart';
import 'app_image.dart';
import 'liquid_glass_ui.dart';

class DesktopProfile extends StatelessWidget {
  const DesktopProfile({
    super.key,
    required this.name,
    required this.email,
    required this.photo,
    required this.uploading,
    required this.address,
    required this.addressCount,
    required this.favorites,
    required this.couponCount,
    this.featuredCouponCode,
    required this.couponApplied,
    required this.plus,
    required this.referral,
    required this.onPhoto,
    required this.onAddresses,
    required this.onFavorites,
    required this.onOrders,
    required this.onSettings,
    required this.onSupport,
    required this.onCoupon,
    required this.onCoupons,
    required this.onSignOut,
  });

  final String name, email, address;
  final String? photo;
  final String? featuredCouponCode;
  final List<String> favorites;
  final int addressCount, couponCount;
  final bool uploading, couponApplied;
  final Widget? plus;
  final Widget referral;
  final VoidCallback onPhoto,
      onAddresses,
      onFavorites,
      onOrders,
      onSettings,
      onSupport,
      onCoupon,
      onCoupons,
      onSignOut;

  @override
  Widget build(BuildContext context) {
    final t = AppServices.i18n.t;
    final ink = AppPalette.inkOf(context);
    final red = AppPalette.selectedChipOf(
      context,
      light: AppPalette.crimsonDark,
      dark: const Color(0xFFFF818A),
    );
    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        t('my_profile'),
                        style: TextStyle(
                          color: ink,
                          fontSize: 26,
                          letterSpacing: -0.6,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: onSignOut,
                      style: TextButton.styleFrom(
                        foregroundColor: red,
                        minimumSize: const Size(44, 44),
                      ),
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: Text(t('sign_out')),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _identity(context),
                const SizedBox(height: 22),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 57,
                      child: _group(context, t('profile_account'), [
                        _actions(context),
                      ]),
                    ),
                    const SizedBox(width: 22),
                    Expanded(
                      flex: 43,
                      child: _group(context, t('profile_benefits'), [
                        if (featuredCouponCode != null) ...[
                          _coupon(context),
                          const SizedBox(height: 12),
                        ],
                        if (plus != null) ...[
                          plus!,
                          const SizedBox(height: 12),
                        ],
                        referral,
                      ]),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _group(BuildContext context, String title, List<Widget> children) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 18,
              letterSpacing: -0.35,
              color: AppPalette.inkOf(context),
            ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      );

  Widget _identity(BuildContext context) {
    final t = AppServices.i18n.t;
    final dark = AppPalette.isDark(context);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    final accent = dark ? const Color(0xFFFF8B95) : AppPalette.crimsonDark;
    final border = AppPalette.borderOf(context);
    final statsDivider = Container(width: 1, height: 36, color: border);
    Widget stat(int count, String label, VoidCallback tap) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: tap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 3),
          child: Column(
            children: [
              Text(
                '$count',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: ink,
                  fontSize: 23,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: muted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return AppLiquidGlassSurface(
      borderRadius: 22,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Material(
          color: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final statsWidth = (width * .34).clamp(314.0, 396.0);
          final mapWidth = (width - statsWidth - 396).clamp(152.0, 370.0);
          return Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                top: 0,
                bottom: 0,
                right: statsWidth + 18,
                width: mapWidth,
                child: IgnorePointer(child: _RouteArt(dark: dark)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 21, 18, 21),
                child: Row(
                  children: [
                    Tooltip(
                      message: photo?.isNotEmpty == true
                          ? t('profile_photo_edit')
                          : t('profile_photo'),
                      child: InkResponse(
                        key: const Key('client_profile_avatar_button'),
                        onTap: uploading ? null : onPhoto,
                        radius: 42,
                        child: Stack(
                          children: [
                            AppAvatar(
                              photoUrl: photo,
                              radius: 38,
                              backgroundColor: AppPalette.selectedChipOf(
                                context,
                              ),
                              iconColor: accent,
                              fallbackIcon: Icons.person_rounded,
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: AppPalette.crimson,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    width: 2,
                                    color: AppPalette.surfaceOf(context),
                                  ),
                                ),
                                child: uploading
                                    ? const Padding(
                                        padding: EdgeInsets.all(5),
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: AppPalette.darkInk,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.camera_alt_rounded,
                                        size: 14,
                                        color: AppPalette.darkInk,
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: ink,
                              fontWeight: FontWeight.w800,
                              fontSize: 21,
                              letterSpacing: -.4,
                            ),
                          ),
                          if (email.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: muted, fontSize: 13),
                            ),
                          ],
                          const SizedBox(height: 7),
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: uploading ? null : onPhoto,
                            child: Text(
                              t(
                                photo?.isNotEmpty == true
                                    ? 'profile_change_photo'
                                    : 'profile_add_photo',
                              ),
                              style: TextStyle(
                                color: accent,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: mapWidth),
                    SizedBox(
                      width: statsWidth,
                      child: Row(
                        children: [
                          stat(favorites.length, t('favorites'), onFavorites),
                          statsDivider,
                          stat(
                            addressCount,
                            t('profile_addresses'),
                            onAddresses,
                          ),
                          statsDivider,
                          stat(couponCount, t('coupons'), onCoupons),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
        ),
      ),
    );
  }

  Widget _actions(BuildContext context) {
    final i18n = AppServices.i18n;
    final t = i18n.t;
    final region = AppServices.region.current;
    final border = AppPalette.borderOf(context);
    final isDark = AppPalette.isDark(context);
    final gps = t(
      AppServices.region.autoDetectByGps ? 'gps_auto_short' : 'manual_short',
    );
    Widget action(
      IconData icon,
      String title,
      String detail,
      VoidCallback tap, {
      Key? key,
      required Color light,
      required Color dark,
    }) {
      final accent = isDark ? dark : light;
      return InkWell(
        key: key,
        onTap: tap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 18,
            vertical: MediaQuery.sizeOf(context).width < 990 ? 15 : 12,
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? .13 : .09),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 21, color: accent),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: AppPalette.inkOf(context),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: AppPalette.mutedOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: AppPalette.mutedOf(context),
              ),
            ],
          ),
        ),
      );
    }

    final divider = Divider(
      color: border,
      height: 1,
      indent: 72,
      endIndent: 18,
    );
    return AppLiquidGlassSurface(
      borderRadius: 20,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Material(
          color: Colors.transparent,
          child: Column(
        children: [
          action(
            Icons.location_on_rounded,
            t('saved_addresses'),
            address,
            onAddresses,
            light: AppPalette.crimsonDark,
            dark: const Color(0xFFFF7985),
          ),
          divider,
          action(
            Icons.receipt_long_rounded,
            t('my_orders'),
            t('orders_subtitle'),
            onOrders,
            light: const Color(0xFF1D61BB),
            dark: const Color(0xFF87BBFF),
          ),
          divider,
          action(
            Icons.favorite_rounded,
            t('favorites'),
            favorites.isEmpty
                ? t('profile_explore')
                : favorites.take(2).join(' • '),
            onFavorites,
            light: const Color(0xFFBE185D),
            dark: const Color(0xFFFF88B8),
          ),
          divider,
          action(
            Icons.public_rounded,
            t('profile_region'),
            '${i18n.countryName(region)} (${region.currencyCode}) • $gps • ${t(region.code == 'PT' ? 'profile_pay_pt' : 'profile_pay_br')}',
            onSettings,
            light: const Color(0xFF047857),
            dark: const Color(0xFF51D5B0),
          ),
          divider,
          action(
            Icons.tune_rounded,
            t('app_settings_tile'),
            '${i18n.current.label} • ${t('profile_appearance')} • ${t('app_settings_tile_sub_suffix')}',
            onSettings,
            key: const Key('open_app_settings_tile'),
            light: const Color(0xFF435B76),
            dark: const Color(0xFFB4C7DF),
          ),
          divider,
          action(
            Icons.support_agent_rounded,
            t('help_sac'),
            t('help_sac_sub'),
            onSupport,
            key: const Key('client_settings_support_tile'),
            light: const Color(0xFF036985),
            dark: const Color(0xFF67D5F2),
          ),
        ],
          ),
        ),
      ),
    );
  }

  Widget _coupon(BuildContext context) {
    final t = AppServices.i18n.t;
    final accent = couponApplied
        ? AppPalette.selectedChipOf(
            context,
            light: const Color(0xFF116B3A),
            dark: const Color(0xFF86EFAC),
          )
        : AppPalette.selectedChipOf(
            context,
            light: AppPalette.crimsonDark,
            dark: const Color(0xFFFF858E),
          );
    return AppLiquidGlassSurface(
      borderRadius: 20,
      accentBorderColor: accent,
      tintColor: Color.alphaBlend(
        accent.withValues(alpha: .075),
        AppPalette.surfaceOf(context).withValues(alpha: 0.90),
      ),
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 18),
      child: Row(
          children: [
            Icon(
              couponApplied
                  ? Icons.check_circle_rounded
                  : Icons.confirmation_number_rounded,
              color: accent,
              size: 31,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    featuredCouponCode ?? '',
                    style: TextStyle(
                      color: AppPalette.inkOf(context),
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    t(
                      couponApplied
                          ? 'coupon_applied_btn'
                          : 'profile_coupon_desc',
                    ),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppPalette.mutedOf(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              height: 46,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(
                  8,
                  (_) => Container(
                    width: 1,
                    height: 3,
                    color: accent.withValues(alpha: .45),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            FilledButton(
              key: const Key('profile_apply_coupon'),
              onPressed: onCoupon,
              style: FilledButton.styleFrom(
                backgroundColor: couponApplied
                    ? const Color(0xFF116B3A)
                    : AppPalette.crimson,
                foregroundColor: const Color(0xFFFFFFFF),
                minimumSize: const Size(86, 44),
                padding: const EdgeInsets.symmetric(horizontal: 13),
              ),
              child: Text(
                t(couponApplied ? 'profile_shop' : 'profile_apply'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
    );
  }
}

// Ilustração decorativa do percurso. Não utiliza coordenadas do cliente.
class _RouteArt extends StatelessWidget {
  const _RouteArt({required this.dark});
  final bool dark;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      painter: _RoutePainter(dark),
      child: const Align(
        alignment: FractionalOffset(.79, .29),
        child: Icon(
          Icons.location_on_rounded,
          color: AppPalette.crimson,
          size: 38,
        ),
      ),
    ),
  );
}

class _RoutePainter extends CustomPainter {
  const _RoutePainter(this.dark);
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final area = Offset.zero & size;
    canvas.clipRect(area);
    canvas.drawRect(
      area,
      Paint()
        ..shader = LinearGradient(
          stops: const [0, .45, .73, 1],
          colors: [
            AppPalette.crimson.withValues(alpha: 0),
            AppPalette.crimson.withValues(alpha: dark ? .045 : .022),
            AppPalette.crimson.withValues(alpha: dark ? .19 : .11),
            AppPalette.crimson.withValues(alpha: 0),
          ],
        ).createShader(area),
    );
    final road = (dark ? const Color(0xFFFFC1CB) : const Color(0xFF99565A))
        .withValues(alpha: dark ? .075 : .10);
    final streets = Paint()
      ..style = PaintingStyle.stroke
      ..shader = LinearGradient(
        colors: [
          road.withValues(alpha: 0),
          road,
          road,
          road.withValues(alpha: 0),
        ],
        stops: const [0, .27, .73, 1],
      ).createShader(area);
    for (var i = 0; i < 10; i++) {
      final x = w * i / 9;
      streets.strokeWidth = i == 3 || i == 7 ? 6 : 2;
      canvas.drawLine(Offset(x - 25, 0), Offset(x + 25, h), streets);
    }
    for (var i = -4; i < 8; i++) {
      final y = i * 31.0;
      streets.strokeWidth = i == 4 ? 6 : 2;
      canvas.drawLine(Offset(0, y), Offset(w, y - w * .39), streets);
    }
    final start = Offset(w * .17, h * .62);
    final end = Offset((w - 38) * .79 + 19, (h - 38) * .29 + 35);
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(w * .37, h * -.12, w * .48, h * 1.14, end.dx, end.dy);
    final metric = path.computeMetrics().first;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..color = dark ? const Color(0xFFFF6B79) : AppPalette.crimson;
    for (double d = 0; d < metric.length; d += 11) {
      canvas.drawPath(metric.extractPath(d, d + 5), paint);
    }
    canvas.drawCircle(
      start,
      12,
      Paint()..color = paint.color.withValues(alpha: .16),
    );
    canvas.drawCircle(start, 6, paint..style = PaintingStyle.fill);
    canvas.drawCircle(start, 2.7, Paint()..color = AppPalette.darkInk);
    canvas.drawOval(
      Rect.fromCenter(center: end, width: 28, height: 7),
      Paint()..color = paint.color.withValues(alpha: .2),
    );
  }

  @override
  bool shouldRepaint(_RoutePainter oldDelegate) => oldDelegate.dark != dark;
}
