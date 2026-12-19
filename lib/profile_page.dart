import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'services/storage_service.dart';
import 'widgets/noir_logo.dart';
import 'widgets/state_views.dart';

/// Local profile (idea parity; no backend account — honest local profile).
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});
  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Profile')),
      body: ListenableBuilder(listenable: store, builder: (_, __) => ListView(
        padding: EdgeInsets.all(context.hMargin),
        children: [
          const Center(child: NoirLogo(size: 88)),
          const SizedBox(height: Gaps.lg),
          Center(child: Text(store.profileName, style: AppText.display)),
          Center(child: Text('Local profile — everything stays on this device.',
              style: AppText.body, textAlign: TextAlign.center)),
          const SizedBox(height: Gaps.xl),
          _stat('Favorites', store.favorites.length),
          _stat('Watched', store.history.length),
          _stat('Downloads', store.downloads.length),
          _stat('Collections', store.collections.length),
          _stat('Following', store.followedCreators.length),
          const SizedBox(height: Gaps.lg),
          CupertinoButton(
            color: AppColors.accentStrong,
            borderRadius: BorderRadius.circular(Radii.pill),
            onPressed: () async {
              final ctrl = TextEditingController(text: store.profileName);
              final name = await showCupertinoDialog<String>(context: context, builder: (_) =>
                CupertinoAlertDialog(title: const Text('Display name'),
                  content: CupertinoTextField(controller: ctrl),
                  actions: [
                    CupertinoDialogAction(child: const Text('Cancel'),
                        onPressed: () => Navigator.pop(context)),
                    CupertinoDialogAction(isDefaultAction: true, child: const Text('Save'),
                        onPressed: () => Navigator.pop(context, ctrl.text)),
                  ]));
              if (name != null && name.trim().isNotEmpty) store.setProfileName(name.trim());
            },
            child: const Text('Edit name', style: TextStyle(color: Colors.white)),
          ),
        ],
      )),
    );
  }
  Widget _stat(String label, int value) => ListTile(
        title: Text(label, style: AppText.label),
        trailing: Text('$value', style: AppText.headline),
      );
}

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final store = StorageService.instance;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Notifications')),
      body: ListenableBuilder(listenable: store, builder: (_, __) =>
        store.notifications.isEmpty
            ? const EmptyView(icon: CupertinoIcons.bell, title: 'All quiet',
                message: 'Download and library updates appear here.')
            : ListView.builder(
                itemCount: store.notifications.length,
                itemBuilder: (_, i) => ListTile(
                  leading: Icon(CupertinoIcons.bell_fill, color: AppColors.accentForeground),
                  title: Text(store.notifications[i], style: AppText.label),
                ),
              )),
    );
  }
}
