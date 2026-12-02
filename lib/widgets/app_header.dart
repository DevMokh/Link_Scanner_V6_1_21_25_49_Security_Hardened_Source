import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'app_menu_glyph.dart';
import 'brand_logo.dart';
import 'common.dart';

/// Shared glass header for secondary screens.
class AppHeader extends StatelessWidget {
  const AppHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.icon,
  });

  final String title;
  final String subtitle;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final scaffold = Scaffold.maybeOf(context);
    final hasMenu = scaffold?.hasDrawer ?? false;
    final badge = icon == null
        ? const LinkScannerLogo(size: 38, glowing: false)
        : Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: alpha(C.accentPrimary, 0.12),
              borderRadius: BorderRadius.circular(UiRadius.control),
              border: Border.all(
                color: alpha(C.accentPrimary, 0.24),
                width: 0.8,
              ),
            ),
            child: Icon(icon, color: C.accentPrimary, size: 21),
          );

    return Padding(
      padding: EdgeInsets.fromLTRB(16, top + 8, 16, 12),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(15, 13, 14, 14),
        radius: UiRadius.panel,
        borderColor: alpha(C.accentPrimary, 0.22),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: <Color>[Color(0xFF17273A), Color(0xFF121E2D)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: C.statusSafe,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
                const Expanded(
                  child: Text(
                    'كاشف الروابط  •  فحص محلي',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: C.statusCyan,
                      fontSize: 10,
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                const StatusBadge(
                  label: 'V6',
                  color: C.accentPrimary,
                  dot: false,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                badge,
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: C.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: C.textSecondary,
                          fontSize: 11,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                if (hasMenu) ...[
                  const SizedBox(width: 8),
                  Material(
                    color: alpha(C.backgroundPrimary, 0.75),
                    borderRadius: BorderRadius.circular(13),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(13),
                      onTap: () => scaffold?.openDrawer(),
                      child: Tooltip(
                        message: 'فتح القائمة الجانبية',
                        child: Semantics(
                          button: true,
                          label: 'فتح القائمة الجانبية',
                          child: const SizedBox(
                            width: 42,
                            height: 42,
                            child: Center(child: AppMenuGlyph(size: 21)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
