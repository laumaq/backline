import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/supabase.dart';
import '../../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import 'app_logo.dart';

/// Drawer latéral « sidebar » : identité + studio (record/upload/edit) + compte.
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  void _go(BuildContext context, String route) {
    Navigator.of(context).pop();
    context.go(route);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: const AppLogo(size: 44),
            ),
            const Divider(height: 24),
            _DrawerSectionLabel(l.drawerStudio),
            _DrawerTile(
              icon: Icons.mic,
              label: l.drawerRecord,
              onTap: () => _go(context, '/record'),
            ),
            _DrawerTile(
              icon: Icons.audio_file,
              label: l.drawerUpload,
              onTap: () => _go(context, '/upload'),
            ),
            _DrawerTile(
              icon: Icons.content_cut,
              label: l.drawerEdit,
              onTap: () => _go(context, '/edit'),
            ),
            _DrawerTile(
              icon: Icons.music_note_outlined,
              label: l.drawerMetro,
              onTap: () => _go(context, '/metro'),
            ),
            _DrawerTile(
              icon: Icons.graphic_eq,
              label: l.drawerTuner,
              onTap: () => _go(context, '/tuner'),
            ),
            _DrawerTile(
              icon: Icons.picture_as_pdf,
              label: l.drawerPartitions,
              onTap: () => _go(context, '/partitions'),
            ),
            const Divider(height: 24),
            _DrawerSectionLabel(l.drawerAccount),
            _DrawerTile(
              icon: Icons.groups_outlined,
              label: l.drawerMyGroups,
              onTap: () => _go(context, '/groups'),
            ),
            _DrawerTile(
              icon: Icons.account_balance_wallet_outlined,
              label: l.drawerFinances,
              onTap: () => _go(context, '/finances'),
            ),
            _DrawerTile(
              icon: Icons.notifications_outlined,
              label: l.drawerNotifications,
              onTap: () => _go(context, '/notifications'),
            ),
            _DrawerTile(
              icon: Icons.settings_outlined,
              label: l.drawerSettings,
              onTap: () => _go(context, '/settings'),
            ),
            _DrawerTile(
              icon: Icons.logout,
              label: l.drawerLogout,
              onTap: () {
                Navigator.of(context).pop();
                supabase.auth.signOut();
              },
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                l.drawerFooter,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerSectionLabel extends StatelessWidget {
  final String text;
  const _DrawerSectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          color: AppColors.primary,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 2,
        ),
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _DrawerTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primary),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
    );
  }
}

/// Bouton leading « menu » ouvrant le drawer (à placer dans les AppBar
/// des 5 écrans principaux, qui déclarent `drawer: const AppDrawer()`).
class MenuButton extends StatelessWidget {
  const MenuButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Menu',
      onPressed: () => Scaffold.of(context).openDrawer(),
      icon: const Icon(Icons.menu),
    );
  }
}
